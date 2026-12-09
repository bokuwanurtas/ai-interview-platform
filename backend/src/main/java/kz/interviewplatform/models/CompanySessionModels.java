package kz.interviewplatform.models;

import java.time.OffsetDateTime;
import java.util.UUID;

public final class CompanySessionModels {
    private CompanySessionModels() {}

    public record Row(UUID id, UUID companyId, UUID vacancyId, UUID templateId, UUID candidateId, String status,
               int currentOrdinal, OffsetDateTime deadlineAt, OffsetDateTime expiresAt, OffsetDateTime revokedAt,
               String language, int durationSeconds, int target) {}

    public record Fixed(String text, String topic) {}

    public record TurnRow(int ordinal, String question, String status, String answer, OffsetDateTime submittedAt) {}
}
