package kz.interviewplatform.company;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import org.springframework.http.CacheControl;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;

import java.net.URI;
import java.time.OffsetDateTime;
import java.util.Map;
import java.util.UUID;

@RestController
class CorporateController {
    record Issue(@NotNull UUID vacancyId, @NotNull UUID templateId, OffsetDateTime expiresAt) {}
    record Token(@NotBlank @Size(max = 128) String token) {}
    record Consent(@NotBlank @Size(max = 128) String token, @NotBlank @Size(max = 60) String policyVersion,
                   boolean consent) {}
    record Note(@NotBlank @Size(max = 4000) String note) {}

    private final CompanyInvitations invitations;
    private final CompanySessions sessions;

    CorporateController(CompanyInvitations invitations, CompanySessions sessions) {
        this.invitations = invitations;
        this.sessions = sessions;
    }

    @PostMapping("/api/v1/companies/{cid}/invitations")
    ResponseEntity<CompanyInvitations.Issued> issue(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID cid,
                                                   @Valid @RequestBody Issue input) {
        var result = invitations.issue(actor(jwt), cid, input);
        return ResponseEntity.created(URI.create("/api/v1/companies/" + cid + "/invitations/" + result.id()))
                .cacheControl(CacheControl.noStore()).body(result);
    }

    @GetMapping("/api/v1/companies/{cid}/invitations")
    CompanyInvitations.Page list(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID cid,
            @RequestParam(defaultValue = "") String status, @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "20") int size) {
        return invitations.list(actor(jwt), cid, status, page, size);
    }

    @PostMapping("/api/v1/companies/{cid}/invitations/{iid}/revoke")
    CompanyInvitations.View revoke(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID cid, @PathVariable UUID iid) {
        return invitations.revoke(actor(jwt), cid, iid);
    }

    @PostMapping("/api/v1/invitations/preview")
    ResponseEntity<CompanyInvitations.Preview> preview(@Valid @RequestBody Token request, HttpServletRequest http) {
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .body(invitations.preview(request.token(), http.getRemoteAddr()));
    }

    @PostMapping("/api/v1/invitations/accept")
    ResponseEntity<Map<String,UUID>> accept(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody Consent request,
                                           @RequestHeader("Idempotency-Key") UUID key) {
        var result = invitations.accept(actor(jwt), request.token(), request.policyVersion(), request.consent(), key);
        var response = result.created() ? ResponseEntity.created(URI.create("/api/v1/interviews/" + result.sessionId()))
                : ResponseEntity.ok();
        return response.cacheControl(CacheControl.noStore()).body(Map.of("sessionId", result.sessionId()));
    }

    @GetMapping("/api/v1/interviews/{id}/transcript")
    CompanySessions.CandidateTranscript transcript(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        return sessions.candidateTranscript(actor(jwt), id);
    }

    @GetMapping("/api/v1/companies/{cid}/submissions")
    CompanySessions.Page submissions(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID cid,
            @RequestParam(required = false) UUID vacancyId, @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "20") int size) {
        return sessions.list(actor(jwt), cid, vacancyId, page, size);
    }

    @GetMapping("/api/v1/companies/{cid}/submissions/{id}")
    CompanySessions.Review submission(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID cid, @PathVariable UUID id) {
        return sessions.review(actor(jwt), cid, id);
    }

    @PostMapping("/api/v1/companies/{cid}/submissions/{id}/notes")
    ResponseEntity<CompanySessions.Note> note(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID cid,
                                              @PathVariable UUID id, @Valid @RequestBody Note body) {
        return ResponseEntity.status(201).body(sessions.note(actor(jwt), cid, id, body.note()));
    }

    @PostMapping("/api/v1/companies/{cid}/submissions/{id}/review")
    CompanySessions.Submission mark(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID cid, @PathVariable UUID id) {
        return sessions.markReviewed(actor(jwt), cid, id);
    }

    private static UUID actor(Jwt jwt) { return UUID.fromString(jwt.getSubject()); }
}
