package kz.interviewplatform.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.OffsetDateTime;
import java.util.UUID;

public final class CorporateDtos {
    private CorporateDtos() {}

    public record Issue(@NotNull UUID vacancyId, @NotNull UUID templateId, OffsetDateTime expiresAt) {}

    public record Token(@NotBlank @Size(max = 128) String token) {}

    public record Consent(@NotBlank @Size(max = 128) String token, @NotBlank @Size(max = 60) String policyVersion,
                   boolean consent) {}

    public record Note(@NotBlank @Size(max = 4000) String note) {}
}
