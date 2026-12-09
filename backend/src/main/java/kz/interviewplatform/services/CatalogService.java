package kz.interviewplatform.services;

import java.util.List;
import kz.interviewplatform.ApiProblem;
import kz.interviewplatform.dto.CatalogDtos.Page;
import kz.interviewplatform.dto.CatalogDtos.Specialization;
import kz.interviewplatform.dto.CatalogDtos.Technology;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;

@Service
public class CatalogService {

    private static final String TECHNOLOGIES = """
            FROM technologies t
            WHERE t.active AND (:specialization = '' OR EXISTS (
                SELECT 1 FROM specialization_technologies st JOIN specializations s ON s.id = st.specialization_id
                WHERE st.technology_id = t.id AND s.active AND s.code = :specialization))
                AND (:q = '' OR strpos(lower(t.name), lower(:q)) > 0 OR strpos(lower(t.slug), lower(:q)) > 0)
            """;
    private final JdbcClient jdbc;

    CatalogService(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    public List<Specialization> specializations() {
        return jdbc.sql("""
                SELECT code, display_name AS name FROM specializations
                WHERE active ORDER BY display_name, code
                """).query(Specialization.class).list();
    }

    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public Page technologies(String specialization,
                             String q,
                             int page,
                             int size) {
        if (page < 0 || size < 1 || size > 100 || specialization.length() > 60 || q.length() > 60) {
            throw new ApiProblem(HttpStatus.BAD_REQUEST, "VALIDATION_FAILED", "Invalid catalog filters or pagination.");
        }
        String search = q.strip();
        var items = jdbc.sql("SELECT t.id, t.slug, t.name, t.category " + TECHNOLOGIES
                        + " ORDER BY t.name, t.id LIMIT :size OFFSET :offset")
                .param("specialization", specialization).param("q", search)
                .param("size", size).param("offset", (long) page * size).query(Technology.class).list();
        long total = jdbc.sql("SELECT count(*) " + TECHNOLOGIES)
                .param("specialization", specialization).param("q", search).query(Long.class).single();
        return new Page(items, page, size, total);
    }
}
