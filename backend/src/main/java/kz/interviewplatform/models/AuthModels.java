package kz.interviewplatform.models;

import java.time.OffsetDateTime;
import java.util.UUID;

public final class AuthModels {
    private AuthModels() {}

    public record Account(UUID id, String email, String passwordHash, String displayName, String uiLocale,
                   String preferredLanguage, boolean admin) {}

    public record RefreshSession(UUID id, UUID userId, UUID familyId, OffsetDateTime expiresAt,
                          OffsetDateTime revokedAt, UUID replacedById) {}
}
