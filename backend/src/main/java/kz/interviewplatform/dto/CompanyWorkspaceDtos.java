package kz.interviewplatform.dto;

import java.util.List;
import java.util.UUID;

public final class CompanyWorkspaceDtos {
    private CompanyWorkspaceDtos() {}

    public record Company(UUID id, String name, String description, String website, String role) {}

    public record Membership(UUID companyId, String companyName, String role) {}

    public record Vacancy(UUID id, UUID companyId, String title, String description, String level,
                   List<CompanyDtos.Technology> technologies, String status, long version) {}

    public record VacancyPage(List<Vacancy> items, int page, int size, long total) {}

    public record Template(UUID id, UUID vacancyId, int revision, String status, long version, String language,
                    int durationSeconds, String policyVersion, List<CompanyDtos.Question> questions) {}
}
