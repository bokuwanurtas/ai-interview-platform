package kz.interviewplatform.billing;

import kz.interviewplatform.ApiProblem;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;

import java.time.*;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.UUID;

@Service
public class PracticeQuota {
    static final int LIMIT = 3;
    private static final ZoneId ALMATY = ZoneId.of("Asia/Almaty");
    record Window(OffsetDateTime start, OffsetDateTime end) {}
    record Feature(String feature, int limit, int used, int reserved) {}
    record Entitlements(String planCode, OffsetDateTime windowStart, OffsetDateTime windowEnd, List<Feature> features) {}

    private final JdbcClient jdbc;
    private final Clock clock;

    PracticeQuota(JdbcClient jdbc, Clock clock) { this.jdbc = jdbc; this.clock = clock; }

    /** Called within the transaction that locks and starts the private interview. */
    public void consume(UUID owner, UUID interview, Instant now) {
        var window = window(now);
        var count = jdbc.sql("""
                INSERT INTO practice_quota_buckets (candidate_id, window_start, window_end, used)
                VALUES (?, ?, ?, 1)
                ON CONFLICT (candidate_id, window_start) DO UPDATE SET used = practice_quota_buckets.used + 1
                WHERE practice_quota_buckets.used < ?
                RETURNING used
                """).param(owner).param(window.start()).param(window.end()).param(LIMIT).query(Integer.class).optional();
        if (count.isEmpty()) {
            var error = new ApiProblem(HttpStatus.TOO_MANY_REQUESTS, "QUOTA_EXHAUSTED", "Monthly practice quota exhausted.");
            error.getHeaders().set("Retry-After", Long.toString(Math.max(1, now.until(window.end().toInstant(), ChronoUnit.SECONDS))));
            throw error;
        }
        jdbc.sql("INSERT INTO practice_quota_events (session_key, interview_id, candidate_id, window_start, consumed_at) VALUES (?, ?, ?, ?, ?)")
                .param(interview).param(interview).param(owner).param(window.start()).param(now.atOffset(ZoneOffset.UTC)).update();
    }

    Entitlements entitlements(UUID owner) {
        var window = window(clock.instant());
        int used = jdbc.sql("SELECT used FROM practice_quota_buckets WHERE candidate_id = ? AND window_start = ?")
                .param(owner).param(window.start()).query(Integer.class).optional().orElse(0);
        return new Entitlements("FREE", window.start(), window.end(), List.of(new Feature("PRACTICE_SESSION", LIMIT, used, 0)));
    }

    private static Window window(Instant now) {
        var month = YearMonth.from(now.atZone(ALMATY));
        return new Window(month.atDay(1).atStartOfDay(ALMATY).toInstant().atOffset(ZoneOffset.UTC),
                month.plusMonths(1).atDay(1).atStartOfDay(ALMATY).toInstant().atOffset(ZoneOffset.UTC));
    }
}
