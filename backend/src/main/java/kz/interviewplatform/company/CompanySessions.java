package kz.interviewplatform.company;

import kz.interviewplatform.ApiProblem;
import kz.interviewplatform.RequestRateLimiter;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.*;
import java.util.List;
import java.util.UUID;

import static java.nio.charset.StandardCharsets.UTF_8;
import static kz.interviewplatform.company.CompanyInvitations.hash;
import static kz.interviewplatform.company.CompanyInvitations.utc;

@Service
public class CompanySessions {
    private static final ZoneId ALMATY = ZoneId.of("Asia/Almaty");
    private static final int COMPANY_LIMIT = 30;
    private static final String SESSION = """
            SELECT s.id,s.company_id,s.vacancy_id,s.template_id,s.candidate_id,s.status,s.current_ordinal,s.deadline_at,
                i.expires_at,i.revoked_at,t.language,t.duration_seconds,
                (SELECT count(*) FROM template_questions q WHERE q.template_id=t.id)::integer AS target
            FROM company_interview_sessions s JOIN company_invitations i ON i.id=s.invitation_id
            JOIN interview_templates t ON t.id=s.template_id
            WHERE s.id=? AND s.candidate_id=?
            """;
    record Row(UUID id, UUID companyId, UUID vacancyId, UUID templateId, UUID candidateId, String status,
               int currentOrdinal, OffsetDateTime deadlineAt, OffsetDateTime expiresAt, OffsetDateTime revokedAt,
               String language, int durationSeconds, int target) {}
    record Fixed(String text, String topic) {}
    public record Question(UUID id, int ordinal, String text, String technology, String topic, String source) {}
    public record Session(UUID id, String kind, String mode, String language, String status, String processingState,
                          int targetQuestions, int answeredCount, int currentOrdinal, OffsetDateTime deadlineAt,
                          Instant serverTime, Question currentQuestion, Object lastFeedback, String reportStatus) {}
    public record Mutation(Session session, boolean deadlineExceeded) {}
    record TurnRow(int ordinal, String question, String status, String answer, OffsetDateTime submittedAt) {}
    record Turn(UUID questionId, int ordinal, String question, String status, String answer, OffsetDateTime submittedAt) {}
    record Submission(UUID id, UUID vacancyId, String status, UUID candidateId, OffsetDateTime finishedAt,
                      int answeredCount, int skippedCount, OffsetDateTime reviewedAt) {}
    record Review(UUID id, UUID vacancyId, String status, UUID candidateId, OffsetDateTime finishedAt,
                  int answeredCount, int skippedCount, OffsetDateTime reviewedAt, List<Turn> transcript, List<Note> notes) {}
    record CandidateTranscript(UUID id, UUID vacancyId, String status, OffsetDateTime finishedAt, List<Turn> transcript) {}
    record Note(UUID id, UUID reviewerId, String note, OffsetDateTime createdAt) {}
    record Page(List<Submission> items, int page, int size, long total) {}

    private final JdbcClient jdbc;
    private final CompanyWorkspace workspace;
    private final CompanyInvitations invitations;
    private final Clock clock;
    private final RequestRateLimiter limiter;

    CompanySessions(JdbcClient jdbc, CompanyWorkspace workspace, CompanyInvitations invitations,
                    Clock clock, RequestRateLimiter limiter) {
        this.jdbc = jdbc;
        this.workspace = workspace;
        this.invitations = invitations;
        this.clock = clock;
        this.limiter = limiter;
    }

    public boolean owns(UUID actor, UUID id) {
        return jdbc.sql("SELECT EXISTS (SELECT 1 FROM company_interview_sessions WHERE id=? AND candidate_id=?)")
                .param(id).param(actor).query(Boolean.class).single();
    }

    @Transactional
    public Session get(UUID actor, UUID id) {
        Row row = lock(actor, id);
        Instant now = clock.instant();
        if (expire(row, now)) row = lock(actor, id);
        return view(row, now, true);
    }

    @Transactional
    public Mutation mutate(UUID actor, UUID id, UUID key, String operation, UUID question, String text) {
        Row row = lock(actor, id);
        Instant now = clock.instant();
        boolean expired = expire(row, now);
        if (expired) row = lock(actor, id);
        String keyHash = hash(key.toString());
        String requestHash = hash(question == null ? "" : question + ":" + (text == null ? "" : text));
        var cached = jdbc.sql("""
                SELECT request_hash FROM company_interview_requests WHERE session_id=? AND operation=? AND key_hash=?
                """).param(id).param(operation).param(keyHash).query(String.class).optional();
        if (cached.isPresent() && cached.get().equals(requestHash)) {
            return new Mutation(view(row, now, "START".equals(operation)), false);
        }
        if (expired || "EXPIRED".equals(row.status())) return new Mutation(null, true);
        if (cached.isPresent()) throw new ApiProblem(HttpStatus.CONFLICT, "IDEMPOTENCY_CONFLICT", "Request changed.");

        switch (operation) {
            case "START" -> start(row, now);
            case "ANSWER", "SKIP" -> answer(row, question, text, now);
            case "FINISH" -> {
                if (!"IN_PROGRESS".equals(row.status())) throw CompanyWorkspace.conflict();
                finish(id, "COMPLETED", now);
            }
            case "CANCEL" -> {
                if (!"CREATED".equals(row.status())) throw CompanyWorkspace.conflict();
                finish(id, "CANCELLED", now);
            }
            default -> throw new IllegalArgumentException("Unsupported company operation");
        }
        jdbc.sql("INSERT INTO company_interview_requests(session_id,operation,key_hash,request_hash) VALUES (?,?,?,?)")
                .param(id).param(operation).param(keyHash).param(requestHash).update();
        return new Mutation(view(lock(actor, id), now, "START".equals(operation)), false);
    }

    private void start(Row row, Instant now) {
        if (!"CREATED".equals(row.status()) || row.revokedAt() != null) throw CompanyWorkspace.conflict();
        limiter.check("company-start:" + row.candidateId(), 5);
        invitations.lockOpenVacancy(row.companyId(), row.vacancyId());
        jdbc.sql("SELECT id FROM companies WHERE id=? AND status='ACTIVE' FOR UPDATE")
                .param(row.companyId()).query(UUID.class).optional().orElseThrow(CompanyWorkspace::missing);
        var month = YearMonth.from(now.atZone(ALMATY));
        var start = month.atDay(1).atStartOfDay(ALMATY).toInstant();
        var end = month.plusMonths(1).atDay(1).atStartOfDay(ALMATY).toInstant();
        long count = jdbc.sql("SELECT count(*) FROM company_interview_sessions WHERE company_id=? AND started_at>=? AND started_at<?")
                .param(row.companyId()).param(utc(start)).param(utc(end)).query(Long.class).single();
        if (count >= COMPANY_LIMIT) {
            var error = new ApiProblem(HttpStatus.TOO_MANY_REQUESTS, "QUOTA_EXHAUSTED", "This interview cannot be started at this time.");
            error.getHeaders().set("Retry-After", Long.toString(Math.max(1, Duration.between(now, end).toSeconds())));
            throw error;
        }
        jdbc.sql("""
                UPDATE company_interview_sessions SET status='IN_PROGRESS',started_at=?,deadline_at=?,current_ordinal=1 WHERE id=?
                """).param(utc(now)).param(utc(now.plusSeconds(row.durationSeconds()))).param(row.id()).update();
    }

    private void answer(Row row, UUID question, String text, Instant now) {
        if (!"IN_PROGRESS".equals(row.status()) || !questionId(row.id(), row.currentOrdinal()).equals(question)) {
            throw CompanyWorkspace.conflict();
        }
        limiter.check("company-answer:" + row.candidateId(), 20);
        jdbc.sql("""
                INSERT INTO company_interview_answers(session_id,template_id,ordinal,status,text,submitted_at) VALUES (?,?,?,?,?,?)
                """).param(row.id()).param(row.templateId()).param(row.currentOrdinal())
                .param(text == null ? "SKIPPED" : "SUBMITTED").param(text).param(utc(now)).update();
        if (row.currentOrdinal() == row.target()) finish(row.id(), "COMPLETED", now);
        else jdbc.sql("UPDATE company_interview_sessions SET current_ordinal=current_ordinal+1 WHERE id=?")
                .param(row.id()).update();
    }

    private Row lock(UUID actor, UUID id) {
        return jdbc.sql(SESSION + " FOR UPDATE OF s").param(id).param(actor)
                .query(Row.class).optional().orElseThrow(CompanyWorkspace::missing);
    }

    private boolean expire(Row row, Instant now) {
        if ("CREATED".equals(row.status()) && !now.isBefore(row.expiresAt().toInstant())) {
            finish(row.id(), "CANCELLED", now);
            return true;
        }
        if ("IN_PROGRESS".equals(row.status()) && !now.isBefore(row.deadlineAt().toInstant())) {
            finish(row.id(), "EXPIRED", now);
            return true;
        }
        return false;
    }

    private void finish(UUID id, String status, Instant now) {
        jdbc.sql("UPDATE company_interview_sessions SET status=?,finished_at=? WHERE id=?")
                .param(status).param(utc(now)).param(id).update();
    }

    private Session view(Row row, Instant now, boolean showQuestion) {
        Question question = null;
        if (showQuestion && "IN_PROGRESS".equals(row.status())) {
            var fixed = jdbc.sql("SELECT text, topic_label AS topic FROM template_questions WHERE template_id=? AND ordinal=?")
                    .param(row.templateId()).param(row.currentOrdinal()).query(Fixed.class).single();
            question = new Question(questionId(row.id(), row.currentOrdinal()), row.currentOrdinal(), fixed.text(),
                    "", fixed.topic(), "COMPANY_FIXED");
        }
        int answered = jdbc.sql("SELECT count(*) FROM company_interview_answers WHERE session_id=? AND status='SUBMITTED'")
                .param(row.id()).query(Integer.class).single();
        return new Session(row.id(), "COMPANY", null, row.language(), row.status(), "IDLE", row.target(), answered,
                row.currentOrdinal(), row.deadlineAt(), now, question, null, null);
    }

    private static UUID questionId(UUID session, int ordinal) {
        return UUID.nameUUIDFromBytes((session + ":" + ordinal).getBytes(UTF_8));
    }

    private static final String SUBMISSIONS = """
            SELECT s.id,s.vacancy_id,s.status,s.candidate_id,s.finished_at,s.reviewed_at,
                (SELECT count(*) FROM company_interview_answers a WHERE a.session_id=s.id AND a.status='SUBMITTED')::integer AS answered_count,
                (SELECT count(*) FROM company_interview_answers a WHERE a.session_id=s.id AND a.status='SKIPPED')::integer AS skipped_count
            FROM company_interview_sessions s WHERE s.status IN ('COMPLETED','EXPIRED')
            """;

    @Transactional
    public CandidateTranscript candidateTranscript(UUID actor, UUID id) {
        var row = lock(actor, id);
        if (expire(row, clock.instant())) row = lock(actor, id);
        if (!List.of("COMPLETED", "EXPIRED").contains(row.status())) throw CompanyWorkspace.missing();
        var submission = jdbc.sql(SUBMISSIONS + " AND s.id=? AND s.candidate_id=?").param(id).param(actor)
                .query(Submission.class).optional().orElseThrow(CompanyWorkspace::missing);
        return new CandidateTranscript(id, row.vacancyId(), row.status(), submission.finishedAt(), turns(id));
    }

    Page list(UUID actor, UUID company, UUID vacancy, int page, int size) {
        workspace.company(actor, company);
        if (page < 0 || size < 1 || size > 100) throw CompanyWorkspace.invalid();
        expireCompany(company, null);
        String filter = " AND s.company_id=:company AND (cast(:vacancy as uuid) IS NULL OR s.vacancy_id=:vacancy)";
        var rows = jdbc.sql(SUBMISSIONS + filter + " ORDER BY s.finished_at DESC,s.id DESC LIMIT :size OFFSET :offset")
                .param("company", company).param("vacancy", vacancy).param("size", size).param("offset", (long) page * size)
                .query(Submission.class).list();
        long count = jdbc.sql("SELECT count(*) FROM company_interview_sessions s WHERE s.status IN ('COMPLETED','EXPIRED')" + filter)
                .param("company", company).param("vacancy", vacancy).query(Long.class).single();
        return new Page(rows, page, size, count);
    }

    @Transactional
    public Review review(UUID actor, UUID company, UUID id) {
        var item = submission(actor, company, id);
        var notes = jdbc.sql("SELECT id,reviewer_id,note,created_at FROM company_review_notes WHERE session_id=? ORDER BY created_at,id")
                .param(id).query(Note.class).list();
        workspace.audit(actor, company, "TRANSCRIPT_READ", "COMPANY_INTERVIEW", id);
        return new Review(id, item.vacancyId(), item.status(), item.candidateId(), item.finishedAt(),
                item.answeredCount(), item.skippedCount(), item.reviewedAt(), turns(id), notes);
    }

    @Transactional
    public Note note(UUID actor, UUID company, UUID id, String text) {
        submission(actor, company, id);
        UUID noteId = UUID.randomUUID();
        var now = utc(clock.instant());
        jdbc.sql("INSERT INTO company_review_notes(id,session_id,reviewer_id,note,created_at) VALUES (?,?,?,?,?)")
                .param(noteId).param(id).param(actor).param(text).param(now).update();
        workspace.audit(actor, company, "NOTE_CREATED", "COMPANY_INTERVIEW", id);
        return new Note(noteId, actor, text, now);
    }

    @Transactional
    public Submission markReviewed(UUID actor, UUID company, UUID id) {
        submission(actor, company, id);
        jdbc.sql("UPDATE company_interview_sessions SET reviewed_at=coalesce(reviewed_at,?) WHERE company_id=? AND id=?")
                .param(utc(clock.instant())).param(company).param(id).update();
        workspace.audit(actor, company, "SUBMISSION_REVIEWED", "COMPANY_INTERVIEW", id);
        return submission(actor, company, id);
    }

    private Submission submission(UUID actor, UUID company, UUID id) {
        workspace.company(actor, company);
        expireCompany(company, id);
        return jdbc.sql(SUBMISSIONS + " AND s.company_id=? AND s.id=?").param(company).param(id)
                .query(Submission.class).optional().orElseThrow(CompanyWorkspace::missing);
    }

    private void expireCompany(UUID company, UUID session) {
        var now = utc(clock.instant());
        jdbc.sql("""
                UPDATE company_interview_sessions SET status='EXPIRED',finished_at=?
                WHERE company_id=? AND status='IN_PROGRESS' AND deadline_at<=?
                  AND (cast(? as uuid) IS NULL OR id=?)
                """).param(now).param(company).param(now).param(session).param(session).update();
    }

    private List<Turn> turns(UUID id) {
        return jdbc.sql("""
                SELECT a.ordinal,q.text AS question,a.status,a.text AS answer,a.submitted_at
                FROM company_interview_answers a JOIN template_questions q ON q.template_id=a.template_id AND q.ordinal=a.ordinal
                WHERE a.session_id=? ORDER BY a.ordinal
                """).param(id).query(TurnRow.class).list().stream()
                .map(row -> new Turn(questionId(id, row.ordinal()), row.ordinal(), row.question(), row.status(), row.answer(), row.submittedAt()))
                .toList();
    }
}
