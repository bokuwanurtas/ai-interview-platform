package kz.interviewplatform.dto;

import java.time.Instant;
import java.util.UUID;

public final class AuthSessionDtos {
    private AuthSessionDtos() {}

    public record User(UUID id, String email, String displayName, String uiLocale, String preferredLanguage, boolean admin) {}

    public record Session(User user, String accessToken, String refreshToken, Instant expires) {}

    public record ProfileUpdate(boolean displayNameSet, String displayName, String uiLocale,
                         boolean languageSet, String preferredLanguage) {}
}
