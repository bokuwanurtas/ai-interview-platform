package kz.interviewplatform.company;

import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;

import java.net.URI;
import java.util.List;
import java.util.UUID;

@RestController
class CompanyController {
    enum Level { INTERN, JUNIOR, MIDDLE, SENIOR }
    enum VacancyStatus { DRAFT, OPEN, CLOSED }
    enum Language { ENGLISH, RUSSIAN, KAZAKH, KAZAKH_RUSSIAN_MIXED }

    record CreateCompany(@NotBlank @Size(max = 120) String name, @Size(max = 2000) String description,
                         @Size(max = 2048) String website) {}
    record Technology(UUID catalogId, @NotBlank @Size(max = 60) String label) {}
    record CreateVacancy(@NotBlank @Size(max = 160) String title, @NotBlank @Size(max = 10000) String description,
                         @NotNull Level level, @NotNull @Size(min = 1, max = 5) List<@Valid @NotNull Technology> technologies) {}
    record VacancyPatch(@Size(max = 160) String title, @Size(max = 10000) String description, Level level,
                        @Size(min = 1, max = 5) List<@Valid @NotNull Technology> technologies,
                        VacancyStatus status, @NotNull @PositiveOrZero Long version) {}
    record Question(@NotBlank @Size(max = 4000) String text, @NotBlank @Size(max = 80) String topic,
                    @Size(max = 4000) String reviewerReference) {}
    record CreateTemplate(@NotNull Language language, @NotNull @Min(600) @Max(3600) Integer durationSeconds,
                          @NotBlank @Size(max = 60) String policyVersion,
                          @NotNull @Size(min = 1, max = 5) List<@Valid @NotNull Question> questions) {}
    record Publish(@NotNull @PositiveOrZero Long version) {}

    private final CompanyWorkspace workspace;

    CompanyController(CompanyWorkspace workspace) { this.workspace = workspace; }

    @PostMapping("/api/v1/companies")
    ResponseEntity<CompanyWorkspace.Company> create(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody CreateCompany body) {
        if (body.website() != null) validateWebsite(body.website());
        var result = workspace.create(owner(jwt), body);
        return ResponseEntity.created(URI.create("/api/v1/companies/" + result.id())).body(result);
    }

    @GetMapping("/api/v1/companies")
    List<CompanyWorkspace.Company> all(@AuthenticationPrincipal Jwt jwt) {
        return workspace.companies(owner(jwt));
    }

    @GetMapping("/api/v1/companies/{cid}")
    CompanyWorkspace.Company company(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID cid) {
        return workspace.company(owner(jwt), cid);
    }

    @PostMapping("/api/v1/companies/{cid}/vacancies")
    ResponseEntity<CompanyWorkspace.Vacancy> createVacancy(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID cid,
                                                            @Valid @RequestBody CreateVacancy body) {
        var result = workspace.createVacancy(owner(jwt), cid, body);
        return ResponseEntity.created(URI.create("/api/v1/companies/" + cid + "/vacancies/" + result.id())).body(result);
    }

    @GetMapping("/api/v1/companies/{cid}/vacancies")
    CompanyWorkspace.VacancyPage vacancies(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID cid,
            @RequestParam(defaultValue = "0") int page, @RequestParam(defaultValue = "20") int size) {
        return workspace.vacancies(owner(jwt), cid, page, size);
    }

    @PatchMapping("/api/v1/companies/{cid}/vacancies/{vid}")
    CompanyWorkspace.Vacancy editVacancy(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID cid,
                                         @PathVariable UUID vid, @Valid @RequestBody VacancyPatch body) {
        return workspace.editVacancy(owner(jwt), cid, vid, body);
    }

    @PostMapping("/api/v1/companies/{cid}/vacancies/{vid}/templates")
    ResponseEntity<CompanyWorkspace.Template> template(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID cid,
                                                         @PathVariable UUID vid, @Valid @RequestBody CreateTemplate body) {
        var result = workspace.createTemplate(owner(jwt), cid, vid, body);
        return ResponseEntity.created(URI.create("/api/v1/companies/" + cid + "/templates/" + result.id())).body(result);
    }

    @PostMapping("/api/v1/companies/{cid}/templates/{tid}/publish")
    CompanyWorkspace.Template publish(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID cid,
                                      @PathVariable UUID tid, @Valid @RequestBody Publish body) {
        return workspace.publish(owner(jwt), cid, tid, body.version());
    }

    @GetMapping("/api/v1/companies/{cid}/vacancies/{vid}/templates")
    List<CompanyWorkspace.Template> templates(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID cid, @PathVariable UUID vid) {
        return workspace.templates(owner(jwt), cid, vid);
    }

    private static UUID owner(Jwt jwt) { return UUID.fromString(jwt.getSubject()); }

    private static void validateWebsite(String value) {
        try {
            URI uri = URI.create(value);
            if (uri.getHost() != null && uri.getUserInfo() == null
                    && ("https".equalsIgnoreCase(uri.getScheme()) || "http".equalsIgnoreCase(uri.getScheme()))) return;
        } catch (IllegalArgumentException ignored) { /* Invalid URI. */ }
        throw CompanyWorkspace.invalid();
    }
}
