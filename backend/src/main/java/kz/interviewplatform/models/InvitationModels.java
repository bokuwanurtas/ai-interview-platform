package kz.interviewplatform.models;

import java.time.OffsetDateTime;
import java.util.UUID;

public final class InvitationModels {
    private InvitationModels() {}

    public record Row(UUID id, UUID companyId, UUID vacancyId, UUID templateId, OffsetDateTime expiresAt,
               OffsetDateTime revokedAt, String companyName, String companyStatus, String vacancyTitle,
               String vacancyStatus, String templateStatus, String language, int durationSeconds,
               String policyVersion, UUID sessionId, UUID candidateId, OffsetDateTime startedAt, String sessionStatus) {}
}
