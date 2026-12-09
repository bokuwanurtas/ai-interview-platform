package kz.interviewplatform.dto;

import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.util.List;
import java.util.Locale;
import java.util.UUID;

public final class AuthDtos {
    private AuthDtos() {}

    public record Registration(@NotBlank @Email @Size(max = 254) String email, @NotNull String password,
                        @Size(max = 120) String displayName) {
        public Registration { email = normalize(email); }
    }

    public record Login(@NotBlank @Email @Size(max = 254) String email, @NotNull String password) {
        public Login { email = normalize(email); }
    }

    public record AccessResponse(String accessToken, long expiresIn, AuthSessionDtos.User user) {}

    public record Profile(UUID id, String email, String displayName, String uiLocale, String preferredLanguage,
                   boolean admin, List<CompanyWorkspaceDtos.Membership> companyMemberships) {}

    private static String normalize(String email) {
        return email == null ? null : email.strip().toLowerCase(Locale.ROOT);
    }
}
