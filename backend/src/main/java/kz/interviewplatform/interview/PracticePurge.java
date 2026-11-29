package kz.interviewplatform.interview;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.scheduling.annotation.EnableScheduling;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;
import java.time.Clock;
import java.time.Duration;
import java.time.ZoneOffset;
import java.util.UUID;

@Component
@EnableScheduling
class PracticePurge {
    private final JdbcClient jdbc;
    private final Clock clock;

    PracticePurge(JdbcClient jdbc, Clock clock) {
        this.jdbc = jdbc;
        this.clock = clock;
    }

    @Scheduled(fixedDelayString = "${PRACTICE_PURGE_DELAY_MS:60000}")
    @Transactional
    public void purge() {
        var cutoff = clock.instant().minus(Duration.ofDays(1)).atOffset(ZoneOffset.UTC);
        var ids = jdbc.sql("""
                SELECT id FROM interviews WHERE deleted_at<=? ORDER BY deleted_at,id
                LIMIT 50 FOR UPDATE SKIP LOCKED
                """).param(cutoff).query(UUID.class).list();
        for (var id : ids) {
            jdbc.sql("DELETE FROM practice_reports WHERE interview_id=?").param(id).update();
            jdbc.sql("DELETE FROM idempotency_records WHERE interview_id=?").param(id).update();
            jdbc.sql("DELETE FROM answers WHERE interview_id=?").param(id).update();
            jdbc.sql("DELETE FROM interview_questions WHERE interview_id=?").param(id).update();
            jdbc.sql("DELETE FROM interview_technologies WHERE interview_id=?").param(id).update();
            jdbc.sql("DELETE FROM interviews WHERE id=?").param(id).update();
        }
    }
}
