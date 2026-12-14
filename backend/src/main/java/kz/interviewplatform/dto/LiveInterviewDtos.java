package kz.interviewplatform.dto;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import java.util.List;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

public final class LiveInterviewDtos {
    private LiveInterviewDtos() {}

    public record TurnRequest(
            @NotBlank @Size(max = 120) String industry,
            @NotBlank @Size(max = 120) String profession,
            @Size(max = 8000) String jobDescription,
            @NotBlank @Pattern(regexp = "ENGLISH|RUSSIAN|KAZAKH|KAZAKH_RUSSIAN_MIXED") String language,
            @NotBlank @Pattern(regexp = "INTERN|JUNIOR|MIDDLE|SENIOR") String level,
            @Min(10) @Max(30) int durationMinutes,
            @NotNull @Size(max = 8) List<@NotNull @Valid Exchange> history,
            @Valid Profile profile, @Min(0) @Max(1800) Integer secondsLeft) {}

    public record Profile(@NotNull @Size(max=600) String experience,
                          @NotNull @Size(max=600) String projects,
                          @NotNull @Size(max=600) String skills,
                          @NotNull @Size(max=600) String education) {}

    public record ResumeText(@NotBlank @Size(max=8000) String text) {}
    public record Suggestion(@NotNull @Valid TurnRequest context,
                             @NotBlank @Size(max=2000) String question,
                             @Size(max=2000) String previous) {}

    public record Exchange(@NotBlank @Size(max = 2000) String question,
                           @NotBlank @Size(max = 4000) String answer) {}

    public record TurnResponse(String text, boolean finished) {}
}
