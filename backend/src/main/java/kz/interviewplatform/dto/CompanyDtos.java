package kz.interviewplatform.dto;

import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import java.util.List;
import java.util.UUID;

public final class CompanyDtos {
    private CompanyDtos() {}

    public enum Level { INTERN, JUNIOR, MIDDLE, SENIOR }

    public enum VacancyStatus { DRAFT, OPEN, CLOSED }

    public enum Language { ENGLISH, RUSSIAN, KAZAKH, KAZAKH_RUSSIAN_MIXED }

    public record CreateCompany(@NotBlank @Size(max = 120) String name, @Size(max = 2000) String description,
                         @Size(max = 2048) String website) {}

    public record Technology(UUID catalogId, @NotBlank @Size(max = 60) String label) {}

    public record CreateVacancy(@NotBlank @Size(max = 160) String title, @NotBlank @Size(max = 10000) String description,
                         @NotNull Level level, @NotNull @Size(min = 1, max = 5) List<@Valid @NotNull Technology> technologies) {}

    public record VacancyPatch(@Size(max = 160) String title, @Size(max = 10000) String description, Level level,
                        @Size(min = 1, max = 5) List<@Valid @NotNull Technology> technologies,
                        VacancyStatus status, @NotNull @PositiveOrZero Long version) {}

    public record Question(@NotBlank @Size(max = 4000) String text, @NotBlank @Size(max = 80) String topic,
                    @Size(max = 4000) String reviewerReference) {}

    public record CreateTemplate(@NotNull Language language, @NotNull @Min(600) @Max(3600) Integer durationSeconds,
                          @NotBlank @Size(max = 60) String policyVersion,
                          @NotNull @Size(min = 1, max = 5) List<@Valid @NotNull Question> questions) {}

    public record Publish(@NotNull @PositiveOrZero Long version) {}
}
