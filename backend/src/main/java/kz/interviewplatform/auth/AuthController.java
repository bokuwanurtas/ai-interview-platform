package kz.interviewplatform.auth;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import kz.interviewplatform.ApiProblem;
import kz.interviewplatform.company.CompanyWorkspace;
import kz.interviewplatform.RequestRateLimiter;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseCookie;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.web.csrf.CsrfToken;
import org.springframework.web.bind.annotation.*;
import tools.jackson.databind.JsonNode;

import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

@RestController
class AuthController {
    private static final String COOKIE = "refresh_token";
    private static final Set<String> LOCALES = Set.of("RU", "KZ", "EN");
    private static final Set<String> LANGUAGES = Set.of("ENGLISH", "RUSSIAN", "KAZAKH", "KAZAKH_RUSSIAN_MIXED");

    record Registration(@NotBlank @Email @Size(max = 254) String email, @NotNull String password,
                        @Size(max = 120) String displayName,
                        @Pattern(regexp = "CANDIDATE|COMPANY") String accountType) {
        Registration {
            email = normalize(email);
            if (accountType == null) accountType = "CANDIDATE";
        }
    }
    record Login(@NotBlank @Email @Size(max = 254) String email, @NotNull String password) {
        Login { email = normalize(email); }
    }
    record AccessResponse(String accessToken, long expiresIn, AuthService.User user) {}
    record Profile(UUID id, String email, String displayName, String uiLocale, String preferredLanguage,
                   boolean admin, String accountType, List<CompanyWorkspace.Membership> companyMemberships) {}

    private final CompanyWorkspace companies;
    private final AuthService service;
    private final AuthSettings settings;
    private final RequestRateLimiter limiter;

    AuthController(AuthService service, AuthSettings settings, RequestRateLimiter limiter, CompanyWorkspace companies) {
        this.companies = companies;
        this.service = service;
        this.settings = settings;
        this.limiter = limiter;
    }

    @PostMapping("/api/v1/auth/register")
    ResponseEntity<AuthService.User> register(@Valid @RequestBody Registration input, HttpServletRequest request) {
        checkOrigin(request);
        limiter.check("register:" + request.getRemoteAddr(), 5);
        checkPassword(input.password());
        return ResponseEntity.created(URI.create("/api/v1/me"))
                .body(service.register(input.email(), input.password(), input.displayName(), input.accountType()));
    }

    @PostMapping("/api/v1/auth/login")
    ResponseEntity<AccessResponse> login(@Valid @RequestBody Login input, HttpServletRequest request) {
        checkOrigin(request);
        limiter.check("login-ip:" + request.getRemoteAddr(), 25);
        limiter.check("login-pair:" + request.getRemoteAddr() + ":" + input.email(), 5);
        checkPassword(input.password());
        return sessionResponse(service.login(input.email(), input.password()));
    }

    @GetMapping("/api/v1/auth/csrf")
    ResponseEntity<Map<String, String>> csrf(@RequestAttribute("_csrf") CsrfToken token) {
        return ResponseEntity.ok().header(HttpHeaders.CACHE_CONTROL, "no-store")
                .body(Map.of("token", token.getToken()));
    }

    @PostMapping("/api/v1/auth/refresh")
    ResponseEntity<AccessResponse> refresh(@CookieValue(name = COOKIE, required = false) String raw,
                                           HttpServletRequest request) {
        checkOrigin(request);
        limiter.check("refresh:" + request.getRemoteAddr(), 30);
        return service.refresh(raw).map(this::sessionResponse)
                .orElseThrow(AuthService::unauthorized);
    }

    @PostMapping("/api/v1/auth/logout")
    ResponseEntity<Void> logout(@CookieValue(name = COOKIE, required = false) String raw,
                                HttpServletRequest request) {
        checkOrigin(request);
        service.logout(raw);
        return ResponseEntity.noContent().header(HttpHeaders.SET_COOKIE, cookie("", Duration.ZERO))
                .header(HttpHeaders.CACHE_CONTROL, "no-store").build();
    }

    @GetMapping("/api/v1/me")
    Profile me(@AuthenticationPrincipal Jwt jwt) {
        return profile(service.profile(UUID.fromString(jwt.getSubject())));
    }

    @PatchMapping("/api/v1/me")
    Profile patch(@AuthenticationPrincipal Jwt jwt, @RequestBody JsonNode input) {
        if (!input.isObject() || input.isEmpty() || input.size() !=
                (input.has("displayName") ? 1 : 0) + (input.has("uiLocale") ? 1 : 0)
                        + (input.has("preferredLanguage") ? 1 : 0)) throw invalid();
        String name = value(input, "displayName", true);
        String locale = value(input, "uiLocale", false);
        String language = value(input, "preferredLanguage", true);
        if ((name != null && name.length() > 120) || (locale != null && !LOCALES.contains(locale))
                || (language != null && !LANGUAGES.contains(language))) throw invalid();
        return profile(service.updateProfile(UUID.fromString(jwt.getSubject()),
                new AuthService.ProfileUpdate(input.has("displayName"), name, locale,
                        input.has("preferredLanguage"), language)));
    }

    private static String value(JsonNode input, String key, boolean nullable) {
        var node = input.get(key);
        if (node == null || (nullable && node.isNull())) return null;
        if (!node.isString()) throw invalid();
        return node.asString();
    }

    private Profile profile(AuthService.User user) {
        return new Profile(user.id(), user.email(), user.displayName(), user.uiLocale(),
                user.preferredLanguage(), user.admin(), user.accountType(), companies.memberships(user.id()));
    }

    private void checkOrigin(HttpServletRequest request) {
        boolean nativeFlutter = request.getHeader(HttpHeaders.ORIGIN) == null
                && "flutter-mobile".equals(request.getHeader("X-Client-Type"));
        if (!nativeFlutter && !settings.allowsOrigin(request.getHeader(HttpHeaders.ORIGIN))) {
            throw new ApiProblem(HttpStatus.FORBIDDEN, "ORIGIN_FORBIDDEN", "Request origin is not allowed.");
        }
    }

    private ResponseEntity<AccessResponse> sessionResponse(AuthService.Session session) {
        Duration age = Duration.between(Instant.now(), session.expires());
        return ResponseEntity.ok().header(HttpHeaders.SET_COOKIE,
                        cookie(session.refreshToken(), age.isNegative() ? Duration.ZERO : age))
                .header(HttpHeaders.CACHE_CONTROL, "no-store")
                .body(new AccessResponse(session.accessToken(), AccessTokens.LIFETIME, session.user()));
    }

    private String cookie(String value, Duration age) {
        return ResponseCookie.from(COOKIE, value).httpOnly(true).secure(!settings.localDemo())
                .sameSite("Lax").path("/api/v1/auth").maxAge(age).build().toString();
    }

    private static void checkPassword(String password) {
        if (password.codePointCount(0, password.length()) < 10
                || password.getBytes(StandardCharsets.UTF_8).length > 72 || password.indexOf(0) >= 0) throw invalid();
    }

    private static String normalize(String email) {
        return email == null ? null : email.strip().toLowerCase(Locale.ROOT);
    }

    private static ApiProblem invalid() {
        return new ApiProblem(HttpStatus.BAD_REQUEST, "VALIDATION_FAILED", "Invalid request fields.");
    }
}
