package kz.interviewplatform.dto;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

public final class LiveInterviewDtos {
    private LiveInterviewDtos() {}

    public record TokenRequest(
            @NotBlank @Size(max = 120) String industry,
            @NotBlank @Size(max = 120) String profession,
            @Size(max = 8000) String jobDescription,
            @NotBlank @Pattern(regexp = "ENGLISH|RUSSIAN|KAZAKH|KAZAKH_RUSSIAN_MIXED") String language,
            @NotBlank @Pattern(regexp = "INTERN|JUNIOR|MIDDLE|SENIOR") String level,
            @Min(10) @Max(30) int durationMinutes) {}

    public record TokenResponse(
            String token,
            String model,
            String expireTime,
            java.util.Map<String, Object> setup) {}
}
