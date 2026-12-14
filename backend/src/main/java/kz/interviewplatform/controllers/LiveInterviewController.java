package kz.interviewplatform.controllers;

import jakarta.validation.Valid;
import java.util.UUID;
import kz.interviewplatform.dto.LiveInterviewDtos.*;
import kz.interviewplatform.services.PracticeProfiles;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PutMapping;
import kz.interviewplatform.security.RequestRateLimiter;
import kz.interviewplatform.services.LocalInterviewer;
import lombok.RequiredArgsConstructor;
import org.springframework.http.CacheControl;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1")
@RequiredArgsConstructor
class LiveInterviewController {

    private final LocalInterviewer interviewer;
    private final RequestRateLimiter limiter;

    private final PracticeProfiles profiles;

    @PostMapping("/live/suggestion")
    ResponseEntity<TurnResponse> suggest(@Valid @RequestBody Suggestion input, @AuthenticationPrincipal Jwt jwt) {
        limiter.check("hint:" + jwt.getSubject(), 12);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(interviewer.suggest(input));
    }

    @PostMapping("/resumes/parse")
    ResponseEntity<Profile> parse(@Valid @RequestBody ResumeText input, @AuthenticationPrincipal Jwt jwt) {
        limiter.check("parse:" + jwt.getSubject(), 4);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(interviewer.parse(input));
    }

    @GetMapping("/me/resume")
    ResponseEntity<Profile> get(@AuthenticationPrincipal Jwt jwt) {
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(profiles.get(UUID.fromString(jwt.getSubject())));
    }

    @PutMapping("/me/resume")
    ResponseEntity<Void> save(@Valid @RequestBody Profile profile, @AuthenticationPrincipal Jwt jwt) {
        profiles.save(UUID.fromString(jwt.getSubject()), profile);
        return ResponseEntity.noContent().build();
    }

    @DeleteMapping("/me/resume")
    ResponseEntity<Void> delete(@AuthenticationPrincipal Jwt jwt) {
        profiles.delete(UUID.fromString(jwt.getSubject()));
        return ResponseEntity.noContent().build();
    }

    @PostMapping("/live/turn")
    ResponseEntity<TurnResponse> turn(@Valid @RequestBody TurnRequest request,
                                        @AuthenticationPrincipal Jwt jwt) {
        limiter.check("live-turn:" + jwt.getSubject(), 12);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .body(interviewer.respond(request));
    }
}
