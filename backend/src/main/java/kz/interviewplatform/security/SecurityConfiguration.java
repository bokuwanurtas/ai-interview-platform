package kz.interviewplatform.security;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.net.URI;
import java.util.Set;
import kz.interviewplatform.ApiProblem;
import kz.interviewplatform.security.AuthSettings;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.csrf.CookieCsrfTokenRepository;
import org.springframework.security.web.csrf.CsrfTokenRequestAttributeHandler;
import org.springframework.security.web.servlet.util.matcher.PathPatternRequestMatcher;
import tools.jackson.databind.json.JsonMapper;

@Configuration
public class SecurityConfiguration {
    @Bean
    PasswordEncoder passwordEncoder() {
        return new BCryptPasswordEncoder(12);
    }

    @Bean
    SecurityFilterChain securityFilterChain(HttpSecurity http, AuthSettings settings, JsonMapper mapper,
                                            @org.springframework.beans.factory.annotation.Value("${springdoc.api-docs.enabled:false}") boolean apiDocs) throws Exception {
        var csrf = new CookieCsrfTokenRepository();
        csrf.setHeaderName("X-CSRF-TOKEN");
        csrf.setCookieCustomizer(cookie -> cookie.path("/api/v1/auth").httpOnly(true)
                .secure(!settings.localDemo()).sameSite("Lax"));
        var authCookies = Set.of("/api/v1/auth/refresh", "/api/v1/auth/logout");
        var paths = PathPatternRequestMatcher.withDefaults();
        var privateRoutes = new org.springframework.security.web.util.matcher.OrRequestMatcher(
                paths.matcher(HttpMethod.GET, "/api/v1/me"), paths.matcher(HttpMethod.PATCH, "/api/v1/me"),
                paths.matcher(HttpMethod.POST, "/api/v1/live/turn"),
                paths.matcher(HttpMethod.POST, "/api/v1/live/suggestion"),
                paths.matcher(HttpMethod.POST, "/api/v1/resumes/parse"),
                paths.matcher(HttpMethod.GET, "/api/v1/me/resume"),
                paths.matcher(HttpMethod.PUT, "/api/v1/me/resume"),
                paths.matcher(HttpMethod.DELETE, "/api/v1/me/resume"),
                paths.matcher(HttpMethod.POST, "/api/v1/practice/interviews"),
                paths.matcher(HttpMethod.DELETE, "/api/v1/practice/interviews/{id}"),
                paths.matcher(HttpMethod.GET, "/api/v1/interviews/{id}"),
                paths.matcher(HttpMethod.POST, "/api/v1/interviews/{id}/start"),
                paths.matcher(HttpMethod.POST, "/api/v1/interviews/{id}/answers"),
                paths.matcher(HttpMethod.POST, "/api/v1/interviews/{id}/skip"),
                paths.matcher(HttpMethod.POST, "/api/v1/interviews/{id}/finish"),
                paths.matcher(HttpMethod.POST, "/api/v1/interviews/{id}/cancel"),
                paths.matcher(HttpMethod.GET, "/api/v1/interviews/{id}/report"),
                paths.matcher(HttpMethod.GET, "/api/v1/me/interviews"),
                paths.matcher(HttpMethod.GET, "/api/v1/me/entitlements"),
                paths.matcher(HttpMethod.GET, "/api/v1/companies"),
                paths.matcher(HttpMethod.POST, "/api/v1/companies"),
                paths.matcher(HttpMethod.GET, "/api/v1/companies/{cid}"),
                paths.matcher(HttpMethod.GET, "/api/v1/companies/{cid}/vacancies"),
                paths.matcher(HttpMethod.POST, "/api/v1/companies/{cid}/vacancies"),
                paths.matcher(HttpMethod.PATCH, "/api/v1/companies/{cid}/vacancies/{vid}"),
                paths.matcher(HttpMethod.GET, "/api/v1/companies/{cid}/vacancies/{vid}/templates"),
                paths.matcher(HttpMethod.POST, "/api/v1/companies/{cid}/vacancies/{vid}/templates"),
                paths.matcher(HttpMethod.POST, "/api/v1/companies/{cid}/templates/{tid}/publish"),
                paths.matcher(HttpMethod.GET, "/api/v1/companies/{cid}/invitations"),
                paths.matcher(HttpMethod.POST, "/api/v1/companies/{cid}/invitations"),
                paths.matcher(HttpMethod.POST, "/api/v1/companies/{cid}/invitations/{iid}/revoke"),
                paths.matcher(HttpMethod.POST, "/api/v1/invitations/accept"),
                paths.matcher(HttpMethod.GET, "/api/v1/interviews/{id}/transcript"),
                paths.matcher(HttpMethod.GET, "/api/v1/companies/{cid}/submissions"),
                paths.matcher(HttpMethod.GET, "/api/v1/companies/{cid}/submissions/{id}"),
                paths.matcher(HttpMethod.POST, "/api/v1/companies/{cid}/submissions/{id}/notes"),
                paths.matcher(HttpMethod.POST, "/api/v1/companies/{cid}/submissions/{id}/review"));
        return http
                .sessionManagement(session -> session.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .csrf(config -> config.csrfTokenRepository(csrf)
                        .csrfTokenRequestHandler(new CsrfTokenRequestAttributeHandler())
                        .requireCsrfProtectionMatcher(request ->
                                "POST".equals(request.getMethod()) && authCookies.contains(request.getServletPath())))
                .oauth2ResourceServer(server -> server.jwt(jwt -> {})
                        .authenticationEntryPoint((request, response, failure) ->
                                problem(mapper, request, response, HttpStatus.UNAUTHORIZED, "UNAUTHORIZED")))
                .exceptionHandling(errors -> errors
                        .authenticationEntryPoint((request, response, failure) -> {
                            boolean protectedRoute = privateRoutes.matches(request);
                            problem(mapper, request, response, protectedRoute ? HttpStatus.UNAUTHORIZED : HttpStatus.FORBIDDEN,
                                    protectedRoute ? "UNAUTHORIZED" : "FORBIDDEN");
                        })
                        .accessDeniedHandler((request, response, failure) ->
                                problem(mapper, request, response, HttpStatus.FORBIDDEN, "FORBIDDEN")))
                .authorizeHttpRequests(requests -> {
                    // Swagger UI and the OpenAPI JSON are open only when API_DOCS_ENABLED=true (local demo).
                    if (apiDocs) requests.requestMatchers(HttpMethod.GET, "/v3/api-docs", "/v3/api-docs/**",
                            "/swagger-ui.html", "/swagger-ui/**").permitAll();
                    requests
                        .requestMatchers(HttpMethod.GET, "/actuator/health", "/api/v1/auth/csrf",
                                "/api/v1/catalog/specializations", "/api/v1/catalog/technologies", "/api/v1/plans").permitAll()
                        .requestMatchers(HttpMethod.POST, "/api/v1/auth/register", "/api/v1/auth/login",
                                "/api/v1/auth/refresh", "/api/v1/auth/logout", "/api/v1/invitations/preview").permitAll()
                        .requestMatchers(privateRoutes).authenticated()
                        .anyRequest().denyAll();
                })
                .build();
    }

    private void problem(JsonMapper mapper, HttpServletRequest request, HttpServletResponse response,
                         HttpStatus status, String code) throws IOException {
        var body = ApiProblem.body(status, code, status.getReasonPhrase());
        body.setInstance(URI.create(request.getRequestURI()));
        response.setStatus(status.value());
        response.setContentType(MediaType.APPLICATION_PROBLEM_JSON_VALUE);
        // MVC normally flattens ProblemDetail properties. Security runs outside MVC.
        var json = mapper.createObjectNode();
        json.put("type", body.getType().toString());
        json.put("title", body.getTitle());
        json.put("status", body.getStatus());
        json.put("detail", body.getDetail());
        json.put("instance", body.getInstance().toString());
        json.put("code", code);
        json.put("traceId", body.getProperties().get("traceId").toString());
        mapper.writeValue(response.getOutputStream(), json);
    }
}
