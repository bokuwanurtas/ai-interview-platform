package kz.interviewplatform.dto;

import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.util.List;
import java.util.UUID;

public final class PracticeDtos {
    private PracticeDtos() {}

    public enum Mode { PRACTICE, SIMULATION }

    public enum Level { INTERN, JUNIOR, MIDDLE, SENIOR }

    public enum Type { TECHNICAL }

    public enum Language { ENGLISH, RUSSIAN, KAZAKH, KAZAKH_RUSSIAN_MIXED }

    public record Technology(UUID catalogId, @NotNull String label) {}

    public record Config(@NotBlank @Size(max = 60) String specialization,
                  @NotNull @Size(min = 1, max = 5) List<@NotNull @Valid Technology> technologies,
                  @NotNull Level level, @NotNull Type type, @NotNull Mode mode, @NotNull Language language,
                  Language reportLanguage, @Min(1) @Max(5) Integer questionCount, Integer durationSeconds) {}

    public record Answer(@NotNull UUID questionId, @NotNull String text) {}

    public record Skip(@NotNull UUID questionId) {}

    public record Finish(boolean confirm) {}
}
