package kz.interviewplatform.models;

import java.util.UUID;

public final class CompanyModels {
    private CompanyModels() {}

    public record VacancyRow(UUID id, UUID companyId, String title, String description, String level,
                      String technologies, String status, long version) {}

    public record TemplateRow(UUID id, UUID vacancyId, int revision, String status, long version,
                       String language, int durationSeconds, String policyVersion) {}
}
