package kz.interviewplatform.ai;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import kz.interviewplatform.RequestRateLimiter;
import org.springframework.http.CacheControl;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

/** Scores a private practice interview. The result is returned to the candidate only and not stored. */
@RestController
class EvaluationController {
    record PracticeRequest(
            @NotBlank @Size(max = 120) String industry,
            @NotBlank @Size(max = 120) String profession,
            @Size(max = 8000) String jobDescription,
            @NotBlank @Pattern(regexp = "ENGLISH|RUSSIAN|KAZAKH|KAZAKH_RUSSIAN_MIXED") String language,
            @NotBlank @Pattern(regexp = "INTERN|JUNIOR|MIDDLE|SENIOR") String level,
            @NotNull @Size(max = TranscriptEntry.MAX_ENTRIES) List<@Valid @NotNull TranscriptEntry> transcript) {}

    private final InterviewEvaluator evaluator;
    private final RequestRateLimiter limiter;

    EvaluationController(InterviewEvaluator evaluator, RequestRateLimiter limiter) {
        this.evaluator = evaluator;
        this.limiter = limiter;
    }

    @PostMapping("/api/v1/evaluations/practice")
    ResponseEntity<InterviewEvaluator.Evaluation> practice(@AuthenticationPrincipal Jwt jwt,
                                                            @Valid @RequestBody PracticeRequest request) {
        limiter.check("evaluate-practice:" + jwt.getSubject(), 5);
        var context = new InterviewEvaluator.Context(request.industry(), request.profession(), request.level(),
                request.language(), request.jobDescription());
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .body(evaluator.evaluate(context, request.transcript()));
    }
}
