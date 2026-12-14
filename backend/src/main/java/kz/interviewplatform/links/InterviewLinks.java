package kz.interviewplatform.links;

import kz.interviewplatform.ApiProblem;
import kz.interviewplatform.ai.InterviewEvaluator;
import kz.interviewplatform.ai.TranscriptEntry;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import tools.jackson.databind.json.JsonMapper;

import java.security.SecureRandom;
import java.time.OffsetDateTime;
import java.util.Base64;
import java.util.List;
import java.util.UUID;

/**
 * Company interview links. A company creates a link with fixed interview parameters and sends it to people.
 * Every candidate account gets exactly one attempt per link (DB unique constraint). The attempt is saved
 * while the interview runs, so a crash or lost connection resumes the same attempt instead of burning it.
 */
@Service
public class InterviewLinks {
    private static final SecureRandom RANDOM = new SecureRandom();

    record LinkRow(UUID id, UUID companyUserId, String token, String title, String industry, String profession,
                   String jobDescription, String language, String level, int durationMinutes, boolean active,
                   OffsetDateTime createdAt, String companyName) {}
    public record LinkView(UUID id, String token, String title, String industry, String profession,
                           String jobDescription, String language, String level, int durationMinutes,
                           boolean active, OffsetDateTime createdAt, int completedCount, int inProgressCount) {}
    public record AttemptSummary(UUID id, String candidateName, String candidateEmail, String status,
                                 String evaluationStatus, Integer score, OffsetDateTime startedAt,
                                 OffsetDateTime finishedAt) {}
    public record AttemptDetail(UUID id, String candidateName, String candidateEmail, String status,
                                String evaluationStatus, Integer score, OffsetDateTime startedAt,
                                OffsetDateTime finishedAt, int elapsedSeconds,
                                InterviewEvaluator.Evaluation evaluation, List<TranscriptEntry> transcript) {}
    /** What the candidate sees. Never contains a score. */
    public record CandidateView(String companyName, String title, String industry, String profession,
                                String language, String level, int durationMinutes, String status,
                                int elapsedSeconds) {}
    record AttemptRow(UUID id, UUID linkId, UUID candidateId, String status, String transcript, int elapsedSeconds) {}
    /** Result of starting/resuming. timedOut = the time was already used up, the attempt got completed now. */
    record Begin(UUID attemptId, LinkRow link, List<TranscriptEntry> transcript, int elapsedSeconds, boolean timedOut) {}

    private static final String LINK = """
            SELECT l.id, l.company_user_id, l.token, l.title, l.industry, l.profession, l.job_description,
                   l.language, l.level, l.duration_minutes, l.active, l.created_at,
                   coalesce(nullif(btrim(u.display_name), ''), 'Компания') AS company_name
            FROM interview_links l JOIN users u ON u.id = l.company_user_id
            """;
    private static final String ATTEMPT_SUMMARY = """
            SELECT a.id, coalesce(nullif(btrim(u.display_name), ''), u.email_normalized) AS candidate_name,
                   u.email_normalized AS candidate_email, a.status, a.evaluation_status, a.score,
                   a.started_at, a.finished_at
            FROM interview_link_attempts a JOIN users u ON u.id = a.candidate_id
            """;

    private final JdbcClient jdbc;
    private final JsonMapper mapper;

    InterviewLinks(JdbcClient jdbc, JsonMapper mapper) {
        this.jdbc = jdbc;
        this.mapper = mapper;
    }

    // ---------- company side ----------

    @Transactional
    public LinkView create(UUID company, LinkController.CreateLink input) {
        requireAccount(company, "COMPANY");
        UUID id = UUID.randomUUID();
        byte[] secret = new byte[24];
        RANDOM.nextBytes(secret);
        String token = Base64.getUrlEncoder().withoutPadding().encodeToString(secret);
        String job = input.jobDescription() == null || input.jobDescription().isBlank() ? null : input.jobDescription().strip();
        jdbc.sql("""
                INSERT INTO interview_links (id, company_user_id, token, title, industry, profession, job_description,
                                             language, level, duration_minutes)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """).param(id).param(company).param(token).param(input.title().strip()).param(input.industry().strip())
                .param(input.profession().strip()).param(job).param(input.language()).param(input.level())
                .param(input.durationMinutes()).update();
        return links(company).stream().filter(link -> link.id().equals(id)).findFirst().orElseThrow();
    }

    public List<LinkView> links(UUID company) {
        requireAccount(company, "COMPANY");
        return jdbc.sql("""
                SELECT l.id, l.token, l.title, l.industry, l.profession, l.job_description, l.language, l.level,
                       l.duration_minutes, l.active, l.created_at,
                       (SELECT count(*) FROM interview_link_attempts a WHERE a.link_id = l.id AND a.status = 'COMPLETED')::integer AS completed_count,
                       (SELECT count(*) FROM interview_link_attempts a WHERE a.link_id = l.id AND a.status = 'IN_PROGRESS')::integer AS in_progress_count
                FROM interview_links l WHERE l.company_user_id = ? ORDER BY l.created_at DESC, l.id DESC
                """).param(company).query(LinkView.class).list();
    }

    @Transactional
    public LinkView setActive(UUID company, UUID linkId, boolean active) {
        ownedLink(company, linkId);
        jdbc.sql("UPDATE interview_links SET active = ? WHERE id = ?").param(active).param(linkId).update();
        return links(company).stream().filter(link -> link.id().equals(linkId)).findFirst().orElseThrow();
    }

    /** Candidates of one link, strongest first. Attempts still in progress go last. */
    @Transactional
    public List<AttemptSummary> attempts(UUID company, UUID linkId) {
        var link = ownedLink(company, linkId);
        // Close attempts whose time is used up or that were abandoned for a day.
        jdbc.sql("""
                UPDATE interview_link_attempts SET status = 'COMPLETED', finished_at = now()
                WHERE link_id = ? AND status = 'IN_PROGRESS'
                  AND (elapsed_seconds >= ? OR updated_at < now() - interval '24 hours')
                """).param(linkId).param(link.durationMinutes() * 60).update();
        return jdbc.sql(ATTEMPT_SUMMARY + """
                WHERE a.link_id = ?
                ORDER BY (a.status = 'COMPLETED') DESC, a.score DESC NULLS LAST, a.finished_at, a.started_at
                """).param(linkId).query(AttemptSummary.class).list();
    }

    public AttemptDetail attempt(UUID company, UUID linkId, UUID attemptId) {
        ownedLink(company, linkId);
        var summary = jdbc.sql(ATTEMPT_SUMMARY + " WHERE a.link_id = ? AND a.id = ?").param(linkId).param(attemptId)
                .query(AttemptSummary.class).optional().orElseThrow(InterviewLinks::notFound);
        record Extra(String transcript, String evaluation, int elapsedSeconds) {}
        var extra = jdbc.sql("""
                SELECT transcript::text AS transcript, evaluation::text AS evaluation, elapsed_seconds
                FROM interview_link_attempts WHERE id = ?
                """).param(attemptId).query(Extra.class).single();
        var evaluation = extra.evaluation() == null ? null
                : mapper.readValue(extra.evaluation(), InterviewEvaluator.Evaluation.class);
        return new AttemptDetail(summary.id(), summary.candidateName(), summary.candidateEmail(), summary.status(),
                summary.evaluationStatus(), summary.score(), summary.startedAt(), summary.finishedAt(),
                extra.elapsedSeconds(), evaluation, transcript(extra.transcript()));
    }

    /** Completed attempts of a link that still have no score and are not being evaluated right now. */
    List<UUID> unevaluated(UUID linkId) {
        return jdbc.sql("""
                SELECT id FROM interview_link_attempts
                WHERE link_id = ? AND status = 'COMPLETED' AND evaluation_status <> 'READY'
                  AND (evaluation_attempted_at IS NULL OR evaluation_attempted_at < now() - interval '2 minutes')
                """).param(linkId).query(UUID.class).list();
    }

    // ---------- candidate side ----------

    public CandidateView open(UUID candidate, String token) {
        var link = usableLink(candidate, token);
        var attempt = attemptOf(link.id(), candidate, false);
        String status = attempt == null ? "NOT_STARTED" : attempt.status();
        return new CandidateView(link.companyName(), link.title(), link.industry(), link.profession(),
                link.language(), link.level(), link.durationMinutes(), status,
                attempt == null ? 0 : attempt.elapsedSeconds());
    }

    /** Creates the single attempt, or returns the existing unfinished one so the candidate can continue. */
    @Transactional
    public Begin begin(UUID candidate, String token) {
        var link = usableLink(candidate, token);
        jdbc.sql("""
                INSERT INTO interview_link_attempts (id, link_id, candidate_id) VALUES (?, ?, ?)
                ON CONFLICT (link_id, candidate_id) DO NOTHING
                """).param(UUID.randomUUID()).param(link.id()).param(candidate).update();
        var attempt = attemptOf(link.id(), candidate, true);
        if ("COMPLETED".equals(attempt.status())) throw alreadyCompleted();
        if (attempt.elapsedSeconds() >= link.durationMinutes() * 60) {
            complete(attempt.id());
            return new Begin(attempt.id(), link, List.of(), attempt.elapsedSeconds(), true);
        }
        jdbc.sql("UPDATE interview_link_attempts SET updated_at = now() WHERE id = ?").param(attempt.id()).update();
        return new Begin(attempt.id(), link, transcript(attempt.transcript()), attempt.elapsedSeconds(), false);
    }

    /** Saves progress while the interview is running. */
    @Transactional
    public void checkpoint(UUID candidate, UUID attemptId, List<TranscriptEntry> transcript, int elapsedSeconds) {
        var attempt = ownAttempt(candidate, attemptId);
        if ("COMPLETED".equals(attempt.status())) throw alreadyCompleted();
        save(attempt, transcript, elapsedSeconds);
    }

    /** Explicit finish (button or timer). Returns true when the attempt became completed by this call. */
    @Transactional
    public boolean finish(UUID candidate, UUID attemptId, List<TranscriptEntry> transcript, int elapsedSeconds) {
        var attempt = ownAttempt(candidate, attemptId);
        if ("COMPLETED".equals(attempt.status())) return false; // repeated request after a network retry
        save(attempt, transcript, elapsedSeconds);
        complete(attemptId);
        return true;
    }

    // ---------- evaluation job support ----------

    record EvaluationInput(InterviewEvaluator.Context context, List<TranscriptEntry> transcript) {}

    /** Marks the attempt as being evaluated. Returns null if another run owns it or it is already scored. */
    EvaluationInput claimForEvaluation(UUID attemptId) {
        record Row(String industry, String profession, String level, String language, String jobDescription,
                   String transcript) {}
        return jdbc.sql("""
                UPDATE interview_link_attempts a SET evaluation_attempted_at = now()
                FROM interview_links l
                WHERE a.id = ? AND l.id = a.link_id AND a.status = 'COMPLETED' AND a.evaluation_status <> 'READY'
                  AND (a.evaluation_attempted_at IS NULL OR a.evaluation_attempted_at < now() - interval '2 minutes')
                RETURNING l.industry, l.profession, l.level, l.language, l.job_description, a.transcript::text AS transcript
                """).param(attemptId).query(Row.class).optional()
                .map(row -> new EvaluationInput(new InterviewEvaluator.Context(row.industry(), row.profession(),
                        row.level(), row.language(), row.jobDescription()), transcript(row.transcript())))
                .orElse(null);
    }

    void saveEvaluation(UUID attemptId, InterviewEvaluator.Evaluation evaluation) {
        jdbc.sql("""
                UPDATE interview_link_attempts SET evaluation_status = 'READY', score = ?, evaluation = cast(? as jsonb)
                WHERE id = ?
                """).param(evaluation.overallScore()).param(mapper.writeValueAsString(evaluation)).param(attemptId).update();
    }

    void evaluationFailed(UUID attemptId) {
        jdbc.sql("UPDATE interview_link_attempts SET evaluation_status = 'FAILED' WHERE id = ? AND evaluation_status <> 'READY'")
                .param(attemptId).update();
    }

    // ---------- helpers ----------

    private void save(AttemptRow attempt, List<TranscriptEntry> transcript, int elapsedSeconds) {
        int limit = jdbc.sql("SELECT duration_minutes * 60 FROM interview_links WHERE id = ?")
                .param(attempt.linkId()).query(Integer.class).single();
        int elapsed = Math.max(attempt.elapsedSeconds(), Math.min(elapsedSeconds, limit));
        // The client always holds the full transcript; never let a shorter (stale) copy overwrite a longer one.
        boolean replace = transcript.size() >= transcript(attempt.transcript()).size();
        jdbc.sql("""
                UPDATE interview_link_attempts
                SET transcript = CASE WHEN ? THEN cast(? as jsonb) ELSE transcript END,
                    elapsed_seconds = ?, updated_at = now()
                WHERE id = ?
                """).param(replace).param(mapper.writeValueAsString(transcript)).param(elapsed)
                .param(attempt.id()).update();
    }

    private void complete(UUID attemptId) {
        jdbc.sql("""
                UPDATE interview_link_attempts SET status = 'COMPLETED', finished_at = now(), updated_at = now()
                WHERE id = ? AND status = 'IN_PROGRESS'
                """).param(attemptId).update();
    }

    private LinkRow usableLink(UUID candidate, String token) {
        requireAccount(candidate, "CANDIDATE");
        if (token == null || !token.matches("[A-Za-z0-9_-]{20,64}")) throw notFound();
        var link = jdbc.sql(LINK + " WHERE l.token = ?").param(token).query(LinkRow.class).optional()
                .orElseThrow(InterviewLinks::notFound);
        if (!link.active()) throw new ApiProblem(HttpStatus.GONE, "LINK_CLOSED", "The company closed this interview.");
        return link;
    }

    private LinkRow ownedLink(UUID company, UUID linkId) {
        requireAccount(company, "COMPANY");
        return jdbc.sql(LINK + " WHERE l.id = ? AND l.company_user_id = ?").param(linkId).param(company)
                .query(LinkRow.class).optional().orElseThrow(InterviewLinks::notFound);
    }

    private AttemptRow attemptOf(UUID linkId, UUID candidate, boolean lock) {
        return jdbc.sql("""
                SELECT id, link_id, candidate_id, status, transcript::text AS transcript, elapsed_seconds
                FROM interview_link_attempts WHERE link_id = ? AND candidate_id = ?
                """ + (lock ? " FOR UPDATE" : "")).param(linkId).param(candidate)
                .query(AttemptRow.class).optional().orElse(null);
    }

    private AttemptRow ownAttempt(UUID candidate, UUID attemptId) {
        return jdbc.sql("""
                SELECT id, link_id, candidate_id, status, transcript::text AS transcript, elapsed_seconds
                FROM interview_link_attempts WHERE id = ? AND candidate_id = ? FOR UPDATE
                """).param(attemptId).param(candidate).query(AttemptRow.class).optional()
                .orElseThrow(InterviewLinks::notFound);
    }

    private void requireAccount(UUID user, String type) {
        String actual = jdbc.sql("SELECT account_type FROM users WHERE id = ? AND status = 'ACTIVE'")
                .param(user).query(String.class).optional().orElse("");
        if (!type.equals(actual)) {
            throw new ApiProblem(HttpStatus.FORBIDDEN, "COMPANY".equals(type) ? "COMPANY_ONLY" : "CANDIDATE_ONLY",
                    "This action is not available for this account type.");
        }
    }

    private List<TranscriptEntry> transcript(String json) {
        return json == null ? List.of() : List.of(mapper.readValue(json, TranscriptEntry[].class));
    }

    static ApiProblem notFound() {
        return new ApiProblem(HttpStatus.NOT_FOUND, "LINK_NOT_FOUND", "Interview link not found.");
    }

    static ApiProblem alreadyCompleted() {
        return new ApiProblem(HttpStatus.CONFLICT, "ALREADY_COMPLETED", "This interview was already completed.");
    }
}
