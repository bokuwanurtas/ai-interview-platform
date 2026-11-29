package kz.interviewplatform.company;

import kz.interviewplatform.ApiProblem;
import kz.interviewplatform.RequestRateLimiter;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.*;
import java.util.Base64;
import java.util.HexFormat;
import java.util.List;
import java.util.UUID;

@Service
class CompanyInvitations {
    private static final SecureRandom RANDOM = new SecureRandom();
    private static final Duration VALIDITY = Duration.ofDays(7);
    private static final String POLICY =
            "Только отправленные ответы этого интервью увидят уполномоченные участники компании. "
            + "По истечении времени отправленные ответы становятся доступны компании. "
            + "Личная практика остаётся приватной. Для демо используйте синтетические данные.";
    private static final String SELECT = """
            SELECT i.id,i.company_id,i.vacancy_id,i.template_id,i.expires_at,i.revoked_at,
                c.name AS company_name,c.status AS company_status,v.title AS vacancy_title,v.status AS vacancy_status,
                t.status AS template_status,t.language,t.duration_seconds,t.policy_version,
                s.id AS session_id,s.candidate_id,s.started_at,s.status AS session_status
            FROM company_invitations i JOIN companies c ON c.id=i.company_id
            JOIN vacancies v ON v.company_id=i.company_id AND v.id=i.vacancy_id
            JOIN interview_templates t ON t.company_id=i.company_id AND t.id=i.template_id
            LEFT JOIN company_interview_sessions s ON s.invitation_id=i.id
            """;
    record Row(UUID id, UUID companyId, UUID vacancyId, UUID templateId, OffsetDateTime expiresAt,
               OffsetDateTime revokedAt, String companyName, String companyStatus, String vacancyTitle,
               String vacancyStatus, String templateStatus, String language, int durationSeconds,
               String policyVersion, UUID sessionId, UUID candidateId, OffsetDateTime startedAt, String sessionStatus) {}
    record View(UUID id, UUID vacancyId, UUID templateId, String status, OffsetDateTime expiresAt, UUID boundCandidateId) {}
    record Issued(UUID id, UUID vacancyId, UUID templateId, String status, OffsetDateTime expiresAt,
                  UUID boundCandidateId, String token) {}
    record Preview(String companyName, String vacancyTitle, String language, int durationSeconds,
                   String policyVersion, String consentText, OffsetDateTime expiresAt) {}
    record Page(List<View> items, int page, int size, int total) {}
    record Acceptance(UUID sessionId, boolean created) {}

    private final JdbcClient jdbc;
    private final CompanyWorkspace workspace;
    private final Clock clock;
    private final RequestRateLimiter limiter;

    CompanyInvitations(JdbcClient jdbc, CompanyWorkspace workspace, Clock clock, RequestRateLimiter limiter) {
        this.jdbc = jdbc;
        this.workspace = workspace;
        this.clock = clock;
        this.limiter = limiter;
    }

    @Transactional
    public Issued issue(UUID actor, UUID company, CorporateController.Issue input) {
        workspace.requireEditor(actor, company);
        Instant now = clock.instant();
        Instant expires = input.expiresAt() == null ? now.plus(VALIDITY) : input.expiresAt().toInstant();
        if (!expires.isAfter(now) || expires.isAfter(now.plus(VALIDITY))) throw CompanyWorkspace.invalid();
        UUID id = UUID.randomUUID();
        byte[] secret = new byte[32];
        RANDOM.nextBytes(secret);
        String token = Base64.getUrlEncoder().withoutPadding().encodeToString(secret);
        lockOpenVacancy(company, input.vacancyId());
        int inserted = jdbc.sql("""
                INSERT INTO company_invitations(id,company_id,vacancy_id,template_id,token_hash,expires_at,created_by)
                SELECT ?,t.company_id,t.vacancy_id,t.id,?,?,? FROM interview_templates t JOIN vacancies v
                    ON v.id=t.vacancy_id AND v.company_id=t.company_id
                WHERE t.company_id=? AND t.vacancy_id=? AND t.id=? AND t.status='PUBLISHED' AND v.status='OPEN'
                """).param(id).param(hash(token)).param(utc(expires)).param(actor).param(company)
                .param(input.vacancyId()).param(input.templateId()).update();
        if (inserted != 1) throw CompanyWorkspace.conflict();
        workspace.audit(actor, company, "INVITE_ISSUED", "INVITATION", id);
        return new Issued(id, input.vacancyId(), input.templateId(), "ISSUED", utc(expires), null, token);
    }

    Page list(UUID actor, UUID company, String status, int page, int size) {
        workspace.requireEditor(actor, company);
        if (page < 0 || size < 1 || size > 100 || !List.of("", "ISSUED", "ACCEPTED", "REVOKED", "EXPIRED").contains(status)) {
            throw CompanyWorkspace.invalid();
        }
        Instant now = clock.instant();
        var items = jdbc.sql(SELECT + " WHERE i.company_id=? ORDER BY i.created_at DESC,i.id DESC")
                .param(company).query(Row.class).list().stream().map(row -> view(row, now))
                .filter(item -> status.isEmpty() || status.equals(item.status())).toList();
        return new Page(items.stream().skip((long) page * size).limit(size).toList(), page, size, items.size());
    }

    Preview preview(String token, String remote) {
        limiter.check("invite-preview:" + remote, 10);
        var row = token(token, false);
        usable(row, clock.instant());
        return new Preview(row.companyName(), row.vacancyTitle(), row.language(), row.durationSeconds(),
                row.policyVersion(), POLICY, row.expiresAt());
    }

    @Transactional
    public Acceptance accept(UUID actor, String raw, String policy, boolean consent, UUID key) {
        if (!consent) throw new ApiProblem(HttpStatus.FORBIDDEN, "CONSENT_REQUIRED", "Consent is required.");
        Row row = token(raw, true);
        if (!row.policyVersion().equals(policy)) throw new ApiProblem(HttpStatus.CONFLICT, "CONSENT_CHANGED", "Consent policy changed.");
        Instant now = clock.instant();
        if (row.sessionId() != null) {
            if (!actor.equals(row.candidateId())) throw CompanyWorkspace.missing();
            if (row.revokedAt() != null || "CANCELLED".equals(row.sessionStatus())) throw CompanyWorkspace.conflict();
            if (row.startedAt() == null) usable(row, now);
        } else {
            usable(row, now);
        }
        // The invitation row is locked before checking or setting the single candidate binding.
        String keyHash = hash(key.toString());
        jdbc.sql("""
                INSERT INTO company_invitation_accept_requests(candidate_id,key_hash,invitation_id)
                VALUES (?,?,?) ON CONFLICT(candidate_id,key_hash) DO NOTHING
                """).param(actor).param(keyHash).param(row.id()).update();
        UUID previous = jdbc.sql("SELECT invitation_id FROM company_invitation_accept_requests WHERE candidate_id=? AND key_hash=?")
                .param(actor).param(keyHash).query(UUID.class).single();
        if (!previous.equals(row.id())) throw new ApiProblem(HttpStatus.CONFLICT, "IDEMPOTENCY_CONFLICT", "Request changed.");
        if (row.sessionId() != null) return new Acceptance(row.sessionId(), false);
        lockOpenVacancy(row.companyId(), row.vacancyId());
        UUID id = UUID.randomUUID();
        jdbc.sql("""
                INSERT INTO company_interview_sessions (id,invitation_id,company_id,vacancy_id,template_id,
                  candidate_id,consent_policy_version,consented_at) VALUES (?,?,?,?,?,?,?,?)
                """).param(id).param(row.id()).param(row.companyId()).param(row.vacancyId()).param(row.templateId())
                .param(actor).param(policy).param(utc(now)).update();
        workspace.audit(actor, row.companyId(), "INVITE_ACCEPTED", "INVITATION", row.id());
        return new Acceptance(id, true);
    }

    @Transactional
    public View revoke(UUID actor, UUID company, UUID id) {
        workspace.requireEditor(actor, company);
        jdbc.sql("SELECT id FROM company_invitations WHERE company_id=? AND id=? FOR UPDATE")
                .param(company).param(id).query(UUID.class).optional().orElseThrow(CompanyWorkspace::missing);
        var row = jdbc.sql(SELECT + " WHERE i.company_id=? AND i.id=?")
                .param(company).param(id).query(Row.class).optional().orElseThrow(CompanyWorkspace::missing);
        Instant now = clock.instant();
        if (row.revokedAt() != null) return view(row, now);
        if (row.sessionId() != null) {
            String status = jdbc.sql("SELECT status FROM company_interview_sessions WHERE id=? FOR UPDATE")
                    .param(row.sessionId()).query(String.class).single();
            if (!"CREATED".equals(status) && !"CANCELLED".equals(status)) throw CompanyWorkspace.conflict();
            if ("CREATED".equals(status)) jdbc.sql("""
                    UPDATE company_interview_sessions SET status='CANCELLED',finished_at=? WHERE id=?
                    """).param(utc(now)).param(row.sessionId()).update();
        }
        jdbc.sql("UPDATE company_invitations SET revoked_at=? WHERE id=?").param(utc(now)).param(id).update();
        workspace.audit(actor, company, "INVITE_REVOKED", "INVITATION", id);
        return new View(id, row.vacancyId(), row.templateId(), "REVOKED", row.expiresAt(), row.candidateId());
    }

    void lockOpenVacancy(UUID company, UUID vacancy) {
        if (jdbc.sql("SELECT id FROM vacancies WHERE company_id=? AND id=? AND status='OPEN' FOR SHARE")
                .param(company).param(vacancy).query(UUID.class).optional().isEmpty()) throw CompanyWorkspace.conflict();
    }

    private Row token(String raw, boolean lock) {
        if (raw == null || raw.length() != 43 || !raw.matches("[A-Za-z0-9_-]+")) throw CompanyWorkspace.missing();
        if (lock) jdbc.sql("SELECT id FROM company_invitations WHERE token_hash=? FOR UPDATE")
                .param(hash(raw)).query(UUID.class).optional().orElseThrow(CompanyWorkspace::missing);
        return jdbc.sql(SELECT + " WHERE i.token_hash=?")
                .param(hash(raw)).query(Row.class).optional().orElseThrow(CompanyWorkspace::missing);
    }

    private static void usable(Row row, Instant now) {
        if (row.revokedAt() != null || !now.isBefore(row.expiresAt().toInstant())) throw CompanyWorkspace.missing();
        if (!"ACTIVE".equals(row.companyStatus()) || !"OPEN".equals(row.vacancyStatus())
                || !"PUBLISHED".equals(row.templateStatus()) || "CANCELLED".equals(row.sessionStatus())) {
            throw CompanyWorkspace.missing();
        }
    }

    private static View view(Row row, Instant now) {
        String state = row.revokedAt() != null ? "REVOKED"
                : row.startedAt() == null && !now.isBefore(row.expiresAt().toInstant()) ? "EXPIRED"
                : row.sessionId() != null ? "ACCEPTED" : "ISSUED";
        return new View(row.id(), row.vacancyId(), row.templateId(), state, row.expiresAt(), row.candidateId());
    }

    static OffsetDateTime utc(Instant instant) { return instant.atOffset(ZoneOffset.UTC); }

    static String hash(String value) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(value.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException ex) { throw new IllegalStateException(ex); }
    }
}
