package kz.interviewplatform.controllers;

import jakarta.validation.Valid;
import java.net.URI;
import java.util.List;
import java.util.UUID;
import kz.interviewplatform.dto.CompanyDtos.CreateCompany;
import kz.interviewplatform.dto.CompanyDtos.CreateTemplate;
import kz.interviewplatform.dto.CompanyDtos.CreateVacancy;
import kz.interviewplatform.dto.CompanyDtos.Publish;
import kz.interviewplatform.dto.CompanyDtos.VacancyPatch;
import kz.interviewplatform.dto.CompanyWorkspaceDtos;
import kz.interviewplatform.services.CompanyWorkspace;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;

@RestController
class CompanyController {

    private final CompanyWorkspace workspace;

    CompanyController(CompanyWorkspace workspace) { this.workspace = workspace; }

    @PostMapping("/api/v1/companies")
    ResponseEntity<CompanyWorkspaceDtos.Company> create(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody CreateCompany body) {
        if (body.website() != null) validateWebsite(body.website());
        var result = workspace.create(owner(jwt), body);
        return ResponseEntity.created(URI.create("/api/v1/companies/" + result.id())).body(result);
    }

    @GetMapping("/api/v1/companies")
    List<CompanyWorkspaceDtos.Company> all(@AuthenticationPrincipal Jwt jwt) {
        return workspace.companies(owner(jwt));
    }

    @GetMapping("/api/v1/companies/{cid}")
    CompanyWorkspaceDtos.Company company(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID cid) {
        return workspace.company(owner(jwt), cid);
    }

    @PostMapping("/api/v1/companies/{cid}/vacancies")
    ResponseEntity<CompanyWorkspaceDtos.Vacancy> createVacancy(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID cid,
                                                            @Valid @RequestBody CreateVacancy body) {
        var result = workspace.createVacancy(owner(jwt), cid, body);
        return ResponseEntity.created(URI.create("/api/v1/companies/" + cid + "/vacancies/" + result.id())).body(result);
    }

    @GetMapping("/api/v1/companies/{cid}/vacancies")
    CompanyWorkspaceDtos.VacancyPage vacancies(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID cid,
            @RequestParam(defaultValue = "0") int page, @RequestParam(defaultValue = "20") int size) {
        return workspace.vacancies(owner(jwt), cid, page, size);
    }

    @PatchMapping("/api/v1/companies/{cid}/vacancies/{vid}")
    CompanyWorkspaceDtos.Vacancy editVacancy(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID cid,
                                         @PathVariable UUID vid, @Valid @RequestBody VacancyPatch body) {
        return workspace.editVacancy(owner(jwt), cid, vid, body);
    }

    @PostMapping("/api/v1/companies/{cid}/vacancies/{vid}/templates")
    ResponseEntity<CompanyWorkspaceDtos.Template> template(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID cid,
                                                         @PathVariable UUID vid, @Valid @RequestBody CreateTemplate body) {
        var result = workspace.createTemplate(owner(jwt), cid, vid, body);
        return ResponseEntity.created(URI.create("/api/v1/companies/" + cid + "/templates/" + result.id())).body(result);
    }

    @PostMapping("/api/v1/companies/{cid}/templates/{tid}/publish")
    CompanyWorkspaceDtos.Template publish(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID cid,
                                      @PathVariable UUID tid, @Valid @RequestBody Publish body) {
        return workspace.publish(owner(jwt), cid, tid, body.version());
    }

    @GetMapping("/api/v1/companies/{cid}/vacancies/{vid}/templates")
    List<CompanyWorkspaceDtos.Template> templates(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID cid, @PathVariable UUID vid) {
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
