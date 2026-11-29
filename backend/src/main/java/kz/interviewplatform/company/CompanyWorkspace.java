package kz.interviewplatform.company;

import kz.interviewplatform.ApiProblem;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import tools.jackson.databind.json.JsonMapper;

import java.util.List;
import java.util.UUID;

@Service
public class CompanyWorkspace {
    record Company(UUID id, String name, String description, String website, String role) {}
    public record Membership(UUID companyId, String companyName, String role) {}
    record VacancyRow(UUID id, UUID companyId, String title, String description, String level,
                      String technologies, String status, long version) {}
    record Vacancy(UUID id, UUID companyId, String title, String description, String level,
                   List<CompanyController.Technology> technologies, String status, long version) {}
    record VacancyPage(List<Vacancy> items, int page, int size, long total) {}
    record TemplateRow(UUID id, UUID vacancyId, int revision, String status, long version,
                       String language, int durationSeconds, String policyVersion) {}
    record Template(UUID id, UUID vacancyId, int revision, String status, long version, String language,
                    int durationSeconds, String policyVersion, List<CompanyController.Question> questions) {}

    private static final String MEMBERSHIPS = """
            FROM companies c JOIN company_members m ON m.company_id = c.id
            WHERE m.user_id = ? AND m.status = 'ACTIVE' AND c.status = 'ACTIVE'
            """;
    private static final String VACANCY_COLUMNS = """
            SELECT id, company_id, title, description, level, technologies_snapshot::text AS technologies, status, version
            FROM vacancies WHERE company_id = ?
            """;
    private static final String TEMPLATE_COLUMNS = """
            SELECT id, vacancy_id, revision, status, version, language, duration_seconds, policy_version
            FROM interview_templates WHERE company_id = ?
            """;

    private final JdbcClient jdbc;
    private final JsonMapper mapper;

    CompanyWorkspace(JdbcClient jdbc, JsonMapper mapper) {
        this.jdbc = jdbc;
        this.mapper = mapper;
    }

    @Transactional
    public Company create(UUID user, CompanyController.CreateCompany request) {
        UUID id = UUID.randomUUID();
        jdbc.sql("INSERT INTO companies (id, name, description, website, created_by) VALUES (?, ?, ?, ?, ?)")
                .param(id).param(request.name().strip()).param(request.description()).param(request.website()).param(user).update();
        jdbc.sql("INSERT INTO company_members (company_id, user_id, role) VALUES (?, ?, 'OWNER')")
                .param(id).param(user).update();
        return company(user, id);
    }

    List<Company> companies(UUID user) {
        return jdbc.sql("SELECT c.id, c.name, c.description, c.website, m.role " + MEMBERSHIPS + " ORDER BY c.name, c.id")
                .param(user).query(Company.class).list();
    }

    public List<Membership> memberships(UUID user) {
        return jdbc.sql("SELECT c.id AS company_id, c.name AS company_name, m.role " + MEMBERSHIPS + " ORDER BY c.name, c.id")
                .param(user).query(Membership.class).list();
    }

    Company company(UUID user, UUID id) {
        return jdbc.sql("SELECT c.id, c.name, c.description, c.website, m.role " + MEMBERSHIPS + " AND c.id = ?")
                .param(user).param(id).query(Company.class).optional().orElseThrow(CompanyWorkspace::missing);
    }

    @Transactional
    public Vacancy createVacancy(UUID user, UUID company, CompanyController.CreateVacancy request) {
        requireEditor(user, company);
        UUID id = UUID.randomUUID();
        jdbc.sql("""
                INSERT INTO vacancies (id, company_id, title, description, level, technologies_snapshot)
                VALUES (?, ?, ?, ?, ?, cast(? as jsonb))
                """).param(id).param(company).param(request.title().strip()).param(request.description())
                .param(request.level().name()).param(technologies(request.technologies())).update();
        return vacancy(vacancyRow(company, id));
    }

    VacancyPage vacancies(UUID user, UUID company, int page, int size) {
        company(user, company);
        if (page < 0 || size < 1 || size > 100) throw invalid();
        var rows = jdbc.sql(VACANCY_COLUMNS + " ORDER BY created_at DESC, id DESC LIMIT ? OFFSET ?")
                .param(company).param(size).param((long) page * size).query(VacancyRow.class).list();
        long total = jdbc.sql("SELECT count(*) FROM vacancies WHERE company_id = ?").param(company).query(Long.class).single();
        return new VacancyPage(rows.stream().map(this::vacancy).toList(), page, size, total);
    }

    @Transactional
    public Vacancy editVacancy(UUID user, UUID company, UUID id, CompanyController.VacancyPatch patch) {
        requireEditor(user, company);
        var current = vacancyRow(company, id);
        if (patch.version() != current.version()) throw conflict();
        if (patch.title() == null && patch.description() == null && patch.level() == null
                && patch.technologies() == null && patch.status() == null) throw invalid();
        if ((patch.title() != null && patch.title().isBlank()) || (patch.description() != null && patch.description().isBlank())) throw invalid();

        int updated = jdbc.sql("""
                UPDATE vacancies SET title = ?, description = ?, level = ?, technologies_snapshot = cast(? as jsonb),
                  status = ?, version = version + 1, updated_at = now()
                WHERE company_id = ? AND id = ? AND version = ?
                """).param(patch.title() == null ? current.title() : patch.title().strip())
                .param(patch.description() == null ? current.description() : patch.description())
                .param(patch.level() == null ? current.level() : patch.level().name())
                .param(patch.technologies() == null ? current.technologies() : technologies(patch.technologies()))
                .param(patch.status() == null ? current.status() : patch.status().name())
                .param(company).param(id).param(patch.version()).update();
        if (updated != 1) throw conflict();
        return vacancy(vacancyRow(company, id));
    }

    @Transactional
    public Template createTemplate(UUID user, UUID company, UUID vacancy, CompanyController.CreateTemplate request) {
        requireEditor(user, company);
        vacancyRow(company, vacancy);
        UUID id = UUID.randomUUID();
        jdbc.sql("""
                INSERT INTO interview_templates
                (id, company_id, vacancy_id, logical_key, revision, language, duration_seconds, policy_version)
                VALUES (?, ?, ?, ?, 1, ?, ?, ?)
                """).param(id).param(company).param(vacancy).param(id).param(request.language().name())
                .param(request.durationSeconds()).param(request.policyVersion()).update();
        int ordinal = 1;
        for (var question : request.questions()) {
            jdbc.sql("INSERT INTO template_questions (template_id, ordinal, text, topic_label, reviewer_reference) VALUES (?, ?, ?, ?, ?)")
                    .param(id).param(ordinal++).param(question.text()).param(question.topic())
                    .param(question.reviewerReference()).update();
        }
        return template(company, id);
    }

    @Transactional
    public Template publish(UUID user, UUID company, UUID id, long version) {
        requireEditor(user, company);
        template(company, id);
        if (jdbc.sql("""
                UPDATE interview_templates SET status = 'PUBLISHED', version = version + 1, updated_at = now()
                WHERE company_id = ? AND id = ? AND status = 'DRAFT' AND version = ?
                """).param(company).param(id).param(version).update() != 1) throw conflict();
        return template(company, id);
    }

    List<Template> templates(UUID user, UUID company, UUID vacancy) {
        requireEditor(user, company);
        vacancyRow(company, vacancy);
        return jdbc.sql("SELECT id FROM interview_templates WHERE company_id = ? AND vacancy_id = ? ORDER BY created_at DESC, id DESC")
                .param(company).param(vacancy).query(UUID.class).list().stream().map(id -> template(company, id)).toList();
    }

    private VacancyRow vacancyRow(UUID company, UUID id) {
        return jdbc.sql(VACANCY_COLUMNS + " AND id = ?").param(company).param(id)
                .query(VacancyRow.class).optional().orElseThrow(CompanyWorkspace::missing);
    }

    private Vacancy vacancy(VacancyRow row) {
        return new Vacancy(row.id(), row.companyId(), row.title(), row.description(), row.level(),
                List.of(mapper.readValue(row.technologies(), CompanyController.Technology[].class)), row.status(), row.version());
    }

    private Template template(UUID company, UUID id) {
        var row = jdbc.sql(TEMPLATE_COLUMNS + " AND id = ?").param(company).param(id)
                .query(TemplateRow.class).optional().orElseThrow(CompanyWorkspace::missing);
        var questions = jdbc.sql("""
                SELECT text, topic_label AS topic, reviewer_reference FROM template_questions
                WHERE template_id = ? ORDER BY ordinal
                """).param(id).query(CompanyController.Question.class).list();
        return new Template(row.id(), row.vacancyId(), row.revision(), row.status(), row.version(),
                row.language(), row.durationSeconds(), row.policyVersion(), questions);
    }

    private String technologies(List<CompanyController.Technology> input) {
        var resolved = input.stream().map(item -> {
            if (item.catalogId() == null) return item;
            String label = jdbc.sql("SELECT name FROM technologies WHERE id = ? AND active")
                    .param(item.catalogId()).query(String.class).optional().orElseThrow(CompanyWorkspace::invalid);
            return new CompanyController.Technology(item.catalogId(), label);
        }).toList();
        return mapper.writeValueAsString(resolved);
    }

    void requireEditor(UUID user, UUID id) {
        if ("REVIEWER".equals(company(user, id).role())) throw new ApiProblem(
                HttpStatus.FORBIDDEN, "FORBIDDEN", "Company editing is not allowed.");
    }

    void audit(UUID actor, UUID company, String action, String type, UUID resource) {
        jdbc.sql("""
                INSERT INTO audit_events (id,actor_id,company_id,action,resource_type,resource_id,outcome,correlation_id)
                VALUES (?,?,?,?,?,?,'SUCCESS',?)
                """).param(UUID.randomUUID()).param(actor).param(company).param(action).param(type)
                .param(resource).param(UUID.randomUUID()).update();
    }

    static ApiProblem invalid() {
        return new ApiProblem(HttpStatus.BAD_REQUEST, "VALIDATION_FAILED", "Invalid company configuration.");
    }

    static ApiProblem missing() {
        return new ApiProblem(HttpStatus.NOT_FOUND, "RESOURCE_NOT_FOUND", "Resource not found.");
    }

    static ApiProblem conflict() {
        return new ApiProblem(HttpStatus.CONFLICT, "INVALID_STATE", "Company resource changed or is already published.");
    }
}
