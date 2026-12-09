package kz.interviewplatform.dto;

import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

public final class InvitationDtos {
    private InvitationDtos() {}

    public record View(UUID id, UUID vacancyId, UUID templateId, String status, OffsetDateTime expiresAt, UUID boundCandidateId) {}

    public record Issued(UUID id, UUID vacancyId, UUID templateId, String status, OffsetDateTime expiresAt,
                  UUID boundCandidateId, String token) {}

    public record Preview(String companyName, String vacancyTitle, String language, int durationSeconds,
                   String policyVersion, String consentText, OffsetDateTime expiresAt) {}

    public record Page(List<View> items, int page, int size, int total) {}

    public record Acceptance(UUID sessionId, boolean created) {}
}
