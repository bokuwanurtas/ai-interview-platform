package kz.interviewplatform.ai;

import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import kz.interviewplatform.RequestRateLimiter;
import org.springframework.http.CacheControl;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/live")
class LiveInterviewController {
    record TokenRequest(
            @NotBlank @Size(max = 120) String industry,
            @NotBlank @Size(max = 120) String profession,
            @Size(max = 8000) String jobDescription,
            @NotBlank @Pattern(regexp = "ENGLISH|RUSSIAN|KAZAKH|KAZAKH_RUSSIAN_MIXED") String language,
            @NotBlank @Pattern(regexp = "INTERN|JUNIOR|MIDDLE|SENIOR") String level,
            @Min(10) @Max(30) int durationMinutes) {}

    record TokenResponse(
            String token,
            String model,
            String expireTime,
            java.util.Map<String, Object> setup) {}

    private final GeminiLiveTokens tokens;
    private final RequestRateLimiter limiter;

    LiveInterviewController(GeminiLiveTokens tokens, RequestRateLimiter limiter) {
        this.tokens = tokens;
        this.limiter = limiter;
    }

    @PostMapping("/token")
    ResponseEntity<TokenResponse> token(@Valid @RequestBody TokenRequest request,
                                        @AuthenticationPrincipal Jwt jwt) {
        limiter.check("live-token:" + jwt.getSubject(), 3);
        var context = new GeminiLiveTokens.InterviewContext(
                request.industry(), request.profession(), request.jobDescription(), request.language(),
                request.level(), request.durationMinutes());
        var token = tokens.issue(context);
        return ResponseEntity.ok()
                .cacheControl(CacheControl.noStore())
                .body(new TokenResponse(token.name(), "gemini-3.8-live", token.expireTime(), token.setup()));
    }
}
