package kz.interviewplatform.controllers;

import jakarta.validation.Valid;
import kz.interviewplatform.dto.LiveInterviewDtos.TokenRequest;
import kz.interviewplatform.dto.LiveInterviewDtos.TokenResponse;
import kz.interviewplatform.models.LiveInterviewModels;
import kz.interviewplatform.security.RequestRateLimiter;
import kz.interviewplatform.services.GeminiLiveTokens;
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
        var context = new LiveInterviewModels.InterviewContext(
                request.industry(), request.profession(), request.jobDescription(), request.language(),
                request.level(), request.durationMinutes());
        var token = tokens.issue(context);
        return ResponseEntity.ok()
                .cacheControl(CacheControl.noStore())
                .body(new TokenResponse(token.name(), "gemini-3.8-live", token.expireTime(), token.setup()));
    }
}
