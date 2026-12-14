package kz.interviewplatform.links;

import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import kz.interviewplatform.RequestRateLimiter;
import kz.interviewplatform.ai.GeminiLiveTokens;
import kz.interviewplatform.ai.TranscriptEntry;
import org.springframework.http.CacheControl;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Map;
import java.util.UUID;

@RestController
class LinkController {
    record CreateLink(
            @NotBlank @Size(max = 160) String title,
            @NotBlank @Size(max = 120) String industry,
            @NotBlank @Size(max = 120) String profession,
            @Size(max = 8000) String jobDescription,
            @NotBlank @Pattern(regexp = "ENGLISH|RUSSIAN|KAZAKH|KAZAKH_RUSSIAN_MIXED") String language,
            @NotBlank @Pattern(regexp = "INTERN|JUNIOR|MIDDLE|SENIOR") String level,
            @Min(10) @Max(30) int durationMinutes) {}
    record ActiveRequest(boolean active) {}
    record TokenRequest(@NotBlank @Size(max = 64) String token) {}
    record Progress(@NotNull @Size(max = TranscriptEntry.MAX_ENTRIES) List<@Valid @NotNull TranscriptEntry> transcript,
                    @Min(0) @Max(7200) int elapsedSeconds) {}
    record StartResponse(UUID attemptId, int durationMinutes, int elapsedSeconds, List<TranscriptEntry> transcript,
                         String token, String model, Map<String, Object> setup) {}

    private final InterviewLinks links;
    private final LinkEvaluations evaluations;
    private final GeminiLiveTokens liveTokens;
    private final RequestRateLimiter limiter;

    LinkController(InterviewLinks links, LinkEvaluations evaluations, GeminiLiveTokens liveTokens,
                   RequestRateLimiter limiter) {
        this.links = links;
        this.evaluations = evaluations;
        this.liveTokens = liveTokens;
        this.limiter = limiter;
    }

    // ---------- company ----------

    @PostMapping("/api/v1/links")
    ResponseEntity<InterviewLinks.LinkView> create(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody CreateLink body) {
        limiter.check("link-create:" + jwt.getSubject(), 10);
        return ResponseEntity.status(201).cacheControl(CacheControl.noStore()).body(links.create(user(jwt), body));
    }

    @GetMapping("/api/v1/links")
    List<InterviewLinks.LinkView> list(@AuthenticationPrincipal Jwt jwt) {
        return links.links(user(jwt));
    }

    @PostMapping("/api/v1/links/{id}/active")
    InterviewLinks.LinkView active(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id,
                                   @RequestBody ActiveRequest body) {
        return links.setActive(user(jwt), id, body.active());
    }

    @GetMapping("/api/v1/links/{id}/attempts")
    List<InterviewLinks.AttemptSummary> attempts(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        var result = links.attempts(user(jwt), id);
        evaluations.retryMissing(id);
        return result;
    }

    @GetMapping("/api/v1/links/{id}/attempts/{attemptId}")
    InterviewLinks.AttemptDetail attempt(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id,
                                         @PathVariable UUID attemptId) {
        return links.attempt(user(jwt), id, attemptId);
    }

    // ---------- candidate ----------

    @PostMapping("/api/v1/link-interviews/open")
    InterviewLinks.CandidateView open(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody TokenRequest body) {
        limiter.check("link-open:" + jwt.getSubject(), 20);
        return links.open(user(jwt), body.token());
    }

    /** Starts the interview or resumes the unfinished one, and issues a Gemini Live token with the link settings. */
    @PostMapping("/api/v1/link-interviews/start")
    ResponseEntity<StartResponse> start(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody TokenRequest body) {
        limiter.check("live-token:" + jwt.getSubject(), 3);
        var begin = links.begin(user(jwt), body.token());
        if (begin.timedOut()) {
            evaluations.schedule(begin.attemptId());
            throw InterviewLinks.alreadyCompleted();
        }
        var link = begin.link();
        String resume = begin.transcript().isEmpty() ? null : TranscriptEntry.format(begin.transcript());
        int minutesLeft = Math.max(1, (link.durationMinutes() * 60 - begin.elapsedSeconds() + 59) / 60);
        var token = liveTokens.issue(new GeminiLiveTokens.InterviewContext(link.industry(), link.profession(),
                link.jobDescription(), link.language(), link.level(), minutesLeft, true, resume));
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(new StartResponse(begin.attemptId(),
                link.durationMinutes(), begin.elapsedSeconds(), begin.transcript(), token.name(), "gemini-3.8-live",
                token.setup()));
    }

    @PostMapping("/api/v1/link-interviews/{attemptId}/checkpoint")
    ResponseEntity<Void> checkpoint(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID attemptId,
                                    @Valid @RequestBody Progress body) {
        limiter.check("link-checkpoint:" + jwt.getSubject(), 30);
        links.checkpoint(user(jwt), attemptId, body.transcript(), body.elapsedSeconds());
        return ResponseEntity.noContent().build();
    }

    /** Completes the attempt. The response intentionally has no score: the company sees it, the candidate not. */
    @PostMapping("/api/v1/link-interviews/{attemptId}/finish")
    Map<String, String> finish(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID attemptId,
                               @Valid @RequestBody Progress body) {
        limiter.check("link-finish:" + jwt.getSubject(), 10);
        if (links.finish(user(jwt), attemptId, body.transcript(), body.elapsedSeconds())) {
            evaluations.schedule(attemptId);
        }
        return Map.of("status", "COMPLETED");
    }

    private static UUID user(Jwt jwt) {
        return UUID.fromString(jwt.getSubject());
    }
}
