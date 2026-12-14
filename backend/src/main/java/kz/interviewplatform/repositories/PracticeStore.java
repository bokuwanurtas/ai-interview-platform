package kz.interviewplatform.repositories;

import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import kz.interviewplatform.dto.PracticeDtos;
import kz.interviewplatform.models.PracticeModels.HistoryRow;
import kz.interviewplatform.models.PracticeModels.Interview;
import kz.interviewplatform.models.PracticeModels.Question;
import kz.interviewplatform.models.PracticeModels.ReportTurn;
import kz.interviewplatform.models.PracticeModels.Technology;
import kz.interviewplatform.models.QuestionModels;
import kz.interviewplatform.services.MockQuestions;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;
import lombok.RequiredArgsConstructor;

@Repository
@RequiredArgsConstructor
public class PracticeStore {

    private final JdbcClient jdbc;

    public boolean activeSpecialization(String code) {
        return jdbc.sql("SELECT EXISTS (SELECT 1 FROM specializations WHERE code = ? AND active)")
                .param(code).query(Boolean.class).single();
    }

    public Optional<String> catalogLabel(UUID id) {
        return jdbc.sql("SELECT name FROM technologies WHERE id = ? AND active")
                .param(id).query(String.class).optional();
    }

    public void create(UUID id, UUID owner, PracticeDtos.Config config, String reportLanguage,
                int target, int duration) {
        jdbc.sql("""
                INSERT INTO interviews (id, candidate_id, mode, specialization_code, level, language,
                  report_language, configuration_snapshot, target_questions, duration_seconds)
                VALUES (?, ?, ?, ?, ?, ?, ?, jsonb_build_object('schemaVersion', 1, 'promptVersion', cast(? as text)), ?, ?)
                """).param(id).param(owner).param(config.mode().name()).param(config.specialization())
                .param(config.level().name()).param(config.language().name()).param(reportLanguage)
                .param(MockQuestions.VERSION).param(target).param(duration).update();
    }

    public void addTechnology(UUID id, Technology technology, String normalized, int ordinal) {
        jdbc.sql("""
                INSERT INTO interview_technologies (interview_id, technology_id, label_snapshot, normalized_label, ordinal)
                VALUES (?, ?, ?, ?, ?)
                """).param(id).param(technology.id()).param(technology.label())
                .param(normalized).param(ordinal).update();
    }

    public Optional<Interview> lock(UUID id, UUID owner) {
        return jdbc.sql("""
                SELECT id, candidate_id, mode, status, language, level, target_questions,
                       duration_seconds, current_ordinal, deadline_at, report_language, finish_reason
                FROM interviews WHERE id = ? AND candidate_id = ? AND deleted_at IS NULL FOR UPDATE
                """).param(id).param(owner).query(Interview.class).optional();
    }

    public void start(UUID id, Instant now, int duration) {
        jdbc.sql("""
                UPDATE interviews SET status = 'IN_PROGRESS', started_at = ?, deadline_at = ?,
                    current_ordinal = 1, updated_at = ?, version = version + 1 WHERE id = ?
                """).param(utc(now)).param(utc(now.plusSeconds(duration))).param(utc(now)).param(id).update();
    }

    public void advance(UUID id, int ordinal, Instant now) {
        jdbc.sql("UPDATE interviews SET current_ordinal = ?, updated_at = ?, version = version + 1 WHERE id = ?")
                .param(ordinal).param(utc(now)).param(id).update();
    }

    public void finish(UUID id, String status, String reason, Instant now) {
        jdbc.sql("""
                UPDATE interviews SET status = ?, finish_reason = ?, finished_at = ?, updated_at = ?, version = version + 1 WHERE id = ?
                """).param(status).param(reason).param(utc(now)).param(utc(now)).param(id).update();
    }

    public List<String> labels(UUID id) {
        return jdbc.sql("SELECT label_snapshot FROM interview_technologies WHERE interview_id = ? ORDER BY ordinal")
                .param(id).query(String.class).list();
    }

    public void addQuestion(UUID id, int ordinal, QuestionModels.Prompt prompt, String label, String difficulty) {
        jdbc.sql("""
                INSERT INTO interview_questions (id, interview_id, ordinal, prompt_text,
                      technology_label, topic_label, difficulty, source, prompt_version)
                VALUES (?, ?, ?, ?, ?, ?, ?, 'MOCK', ?)
                """).param(UUID.randomUUID()).param(id).param(ordinal).param(prompt.text())
                .param(label).param(prompt.topic()).param(difficulty).param(MockQuestions.VERSION).update();
    }

    public Question question(UUID id, int ordinal) {
        return jdbc.sql("""
                SELECT id, ordinal, prompt_text AS text, technology_label AS technology, topic_label AS topic, source
                FROM interview_questions WHERE interview_id = ? AND ordinal = ?
                """).param(id).param(ordinal).query(Question.class).single();
    }

    public Optional<String> answer(UUID sessionId, UUID questionId) {
        return jdbc.sql("SELECT text FROM answers WHERE interview_id = ? AND question_id = ? AND status = 'SUBMITTED'")
                .param(sessionId).param(questionId).query(String.class).optional();
    }

    public void addAnswer(Interview interview, UUID questionId, String text, Instant now) {
        jdbc.sql("""
                INSERT INTO answers (id, interview_id, question_id, candidate_id, text, submitted_at)
                VALUES (?, ?, ?, ?, ?, ?)
                """).param(UUID.randomUUID()).param(interview.id()).param(questionId)
                .param(interview.candidateId()).param(text).param(utc(now)).update();
    }

    public int answered(UUID id) {
        return jdbc.sql("SELECT count(*) FROM answers WHERE interview_id = ? AND status = 'SUBMITTED'")
                .param(id).query(Integer.class).single();
    }

    public Optional<String> previous(Interview interview, String route, String keyHash, Instant now) {
        return jdbc.sql("""
                SELECT request_hash FROM idempotency_records
                WHERE actor_id = ? AND interview_id = ? AND route_key = ? AND key_hash = ? AND expires_at > ?
                """).param(interview.candidateId()).param(interview.id()).param(route).param(keyHash)
                .param(utc(now)).query(String.class).optional();
    }

    public void remember(Interview interview, String route, String keyHash, String requestHash, Instant now) {
        jdbc.sql("""
                INSERT INTO idempotency_records (actor_id, interview_id, route_key, key_hash, request_hash, expires_at)
                VALUES (?, ?, ?, ?, ?, ?)
                ON CONFLICT (actor_id, interview_id, route_key, key_hash)
                DO UPDATE SET request_hash = excluded.request_hash, expires_at = excluded.expires_at, created_at = now()
                """).param(interview.candidateId()).param(interview.id()).param(route).param(keyHash)
                .param(requestHash).param(utc(now.plusSeconds(86400))).update();
    }

    private static final String HISTORY = """
            FROM (
                SELECT id,kind,status,created_at,finished_at,candidate_id,null::jsonb AS company_tech FROM interviews WHERE deleted_at IS NULL
                UNION ALL
                SELECT s.id,'COMPANY',s.status,s.consented_at,s.finished_at,s.candidate_id,v.technologies_snapshot
                FROM company_interview_sessions s JOIN vacancies v ON v.company_id=s.company_id AND v.id=s.vacancy_id
            ) i WHERE candidate_id = :owner AND (:kind = '' OR kind = :kind) AND (:status = '' OR status = :status)
              AND (:tech = '' OR (kind='PRACTICE' AND EXISTS (
                SELECT 1 FROM interview_technologies t WHERE t.interview_id=i.id AND strpos(t.normalized_label,:tech)>0))
                OR (kind='COMPANY' AND EXISTS (SELECT 1 FROM jsonb_array_elements(i.company_tech) tech
                    WHERE strpos(lower(tech->>'label'),:tech)>0)))
            """;

    public void skip(Interview interview, UUID question, Instant now) {
        jdbc.sql("""
                INSERT INTO answers (id, interview_id, question_id, candidate_id, status, submitted_at)
                VALUES (?, ?, ?, ?, 'SKIPPED', ?)
                """).param(UUID.randomUUID()).param(interview.id()).param(question).param(interview.candidateId())
                .param(utc(now)).update();
    }

    public List<ReportTurn> turns(UUID id) {
        return jdbc.sql("""
                SELECT q.id, q.prompt_text AS question, a.status, a.text AS answer
                FROM interview_questions q LEFT JOIN answers a ON a.question_id = q.id
                WHERE q.interview_id = ? ORDER BY q.ordinal
                """).param(id).query(ReportTurn.class).list();
    }

    public Optional<String> report(UUID id) {
        return jdbc.sql("SELECT snapshot::text FROM practice_reports WHERE interview_id = ?")
                .param(id).query(String.class).optional();
    }

    public void saveReport(UUID id, String snapshot) {
        jdbc.sql("INSERT INTO practice_reports (interview_id, snapshot) VALUES (?, cast(? as jsonb))")
                .param(id).param(snapshot).update();
    }

    public void expireOwned(UUID owner, Instant now) {
        jdbc.sql("""
                UPDATE interviews SET status = 'EXPIRED', finish_reason = 'DEADLINE', finished_at = ?,
                    updated_at = ?, version = version + 1
                WHERE candidate_id = ? AND deleted_at IS NULL AND status = 'IN_PROGRESS' AND deadline_at <= ?
                """).param(utc(now)).param(utc(now)).param(owner).param(utc(now)).update();
    }

    public List<HistoryRow> history(UUID owner, String kind, String status, String tech, int size, long offset) {
        return jdbc.sql("SELECT id, kind, status, created_at, finished_at " + HISTORY
                        + " ORDER BY created_at DESC, id DESC LIMIT :size OFFSET :offset")
                .param("owner", owner).param("kind", kind).param("status", status).param("tech", tech)
                .param("size", size).param("offset", offset).query(HistoryRow.class).list();
    }

    public long historyCount(UUID owner, String kind, String status, String tech) {
        return jdbc.sql("SELECT count(*) " + HISTORY).param("owner", owner).param("kind", kind).param("status", status)
                .param("tech", tech).query(Long.class).single();
    }

    public List<String> companyLabels(UUID owner, UUID id) {
        return jdbc.sql("""
                SELECT tech->>'label' AS label FROM company_interview_sessions s
                JOIN vacancies v ON v.company_id=s.company_id AND v.id=s.vacancy_id
                CROSS JOIN LATERAL jsonb_array_elements(v.technologies_snapshot) tech
                WHERE s.id=? AND s.candidate_id=?
                """).param(id).param(owner).query(String.class).list();
    }

    public void expireCompanyOwned(UUID owner, Instant now) {
        jdbc.sql("""
                UPDATE company_interview_sessions s
                SET status=CASE WHEN s.status='CREATED' THEN 'CANCELLED' ELSE 'EXPIRED' END, finished_at=?
                FROM company_invitations i WHERE i.id=s.invitation_id AND s.candidate_id=? AND
                    ((s.status='CREATED' AND i.expires_at<=?) OR (s.status='IN_PROGRESS' AND s.deadline_at<=?))
                """).param(utc(now)).param(owner).param(utc(now)).param(utc(now)).update();
    }

    public void hide(UUID id, UUID owner, Instant now) {
        jdbc.sql("UPDATE interviews SET deleted_at=?,updated_at=?,version=version+1 WHERE id=? AND candidate_id=?")
                .param(utc(now)).param(utc(now)).param(id).param(owner).update();
    }

    private static OffsetDateTime utc(Instant instant) { return instant.atOffset(ZoneOffset.UTC); }
}
