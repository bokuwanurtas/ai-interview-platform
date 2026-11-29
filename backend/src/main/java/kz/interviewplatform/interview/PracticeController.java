package kz.interviewplatform.interview;

import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import kz.interviewplatform.ApiProblem;
import kz.interviewplatform.company.CompanySessions;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;

import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.util.List;
import java.util.UUID;

@RestController
class PracticeController {
    enum Mode { PRACTICE, SIMULATION }
    enum Level { INTERN, JUNIOR, MIDDLE, SENIOR }
    enum Type { TECHNICAL }
    enum Language { ENGLISH, RUSSIAN, KAZAKH, KAZAKH_RUSSIAN_MIXED }

    record Technology(UUID catalogId, @NotNull String label) {}
    record Config(@NotBlank @Size(max = 60) String specialization,
                  @NotNull @Size(min = 1, max = 5) List<@NotNull @Valid Technology> technologies,
                  @NotNull Level level, @NotNull Type type, @NotNull Mode mode, @NotNull Language language,
                  Language reportLanguage, @Min(1) @Max(5) Integer questionCount, Integer durationSeconds) {}
    record Answer(@NotNull UUID questionId, @NotNull String text) {}

    private final PracticeService practice;

    private final CompanySessions company;
    PracticeController(PracticeService practice, CompanySessions company) { this.practice = practice; this.company = company; }

    @PostMapping("/api/v1/practice/interviews")
    ResponseEntity<PracticeService.Session> create(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody Config config) {
        var session = practice.create(owner(jwt), config);
        return ResponseEntity.created(URI.create("/api/v1/interviews/" + session.id())).body(session);
    }

    @GetMapping("/api/v1/interviews/{id}")
    Object get(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        return company.owns(owner(jwt), id) ? company.get(owner(jwt), id) : practice.get(owner(jwt), id);
    }

    @PostMapping("/api/v1/interviews/{id}/start")
    Object start(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id,
                                  @RequestHeader("Idempotency-Key") UUID key) {
        return company.owns(owner(jwt), id) ? corporate(jwt, id, key, "START", null, null) : checkDeadline(practice.start(owner(jwt), id, key));
    }

    @PostMapping("/api/v1/interviews/{id}/answers")
    ResponseEntity<?> answer(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id,
                                                    @RequestHeader("Idempotency-Key") UUID key,
                                                    @Valid @RequestBody Answer answer) {
        String text = answer.text();
        if (text.length() > 8000 || text.codePointCount(0, text.length()) > 4000 || text.indexOf(0) >= 0
                || !StandardCharsets.UTF_8.newEncoder().canEncode(text)
                || text.codePoints().allMatch(cp -> Character.isWhitespace(cp) || Character.isSpaceChar(cp))) {
            throw new ApiProblem(HttpStatus.BAD_REQUEST, "VALIDATION_FAILED", "Invalid answer text.");
        }
        return ResponseEntity.accepted().body(company.owns(owner(jwt), id) ? corporate(jwt, id, key, "ANSWER", answer.questionId(), answer.text()) : checkDeadline(practice.answer(owner(jwt), id, key, answer)));
    }

    record Skip(@NotNull UUID questionId) {}
    record Finish(boolean confirm) {}

    @PostMapping("/api/v1/interviews/{id}/skip")
    ResponseEntity<?> skip(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id,
            @RequestHeader("Idempotency-Key") UUID key, @Valid @RequestBody Skip request) {
        return ResponseEntity.accepted().body(company.owns(owner(jwt), id) ? corporate(jwt, id, key, "SKIP", request.questionId(), null) : checkDeadline(practice.skip(owner(jwt), id, key, request.questionId())));
    }

    @PostMapping("/api/v1/interviews/{id}/finish")
    Object finish(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id,
            @RequestHeader("Idempotency-Key") UUID key, @RequestBody Finish request) {
        if (!request.confirm()) throw new ApiProblem(HttpStatus.BAD_REQUEST, "CONFIRMATION_REQUIRED", "Confirm finish.");
        return company.owns(owner(jwt), id) ? corporate(jwt, id, key, "FINISH", null, null) : checkDeadline(practice.end(owner(jwt), id, key, false));
    }

    @PostMapping("/api/v1/interviews/{id}/cancel")
    Object cancel(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id,
            @RequestHeader("Idempotency-Key") UUID key) {
        return company.owns(owner(jwt), id) ? corporate(jwt, id, key, "CANCEL", null, null) : checkDeadline(practice.end(owner(jwt), id, key, true));
    }

    @GetMapping("/api/v1/interviews/{id}/report")
    PracticeReports.Report report(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        return practice.report(owner(jwt), id);
    }

    @GetMapping("/api/v1/me/interviews")
    PracticeService.History history(@AuthenticationPrincipal Jwt jwt,
            @RequestParam(defaultValue = "") String kind, @RequestParam(defaultValue = "") String status,
            @RequestParam(defaultValue = "") String tech, @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "20") int size) {
        return practice.history(owner(jwt), kind, status, tech, page, size);
    }

    @DeleteMapping("/api/v1/practice/interviews/{id}")
    ResponseEntity<Void> delete(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        practice.delete(owner(jwt), id);
        return ResponseEntity.noContent().build();
    }

    private CompanySessions.Session corporate(Jwt jwt, UUID id, UUID key, String op, UUID question, String text) {
        var result = company.mutate(owner(jwt), id, key, op, question, text);
        if (result.deadlineExceeded()) {
            throw new ApiProblem(HttpStatus.CONFLICT, "DEADLINE_EXCEEDED", "The interview deadline has passed.");
        }
        return result.session();
    }

    private static PracticeService.Session checkDeadline(PracticeService.Mutation result) {
        if (result.deadlineExceeded()) {
            throw new ApiProblem(HttpStatus.CONFLICT, "DEADLINE_EXCEEDED", "The interview deadline has passed.");
        }
        return result.session();
    }

    private static UUID owner(Jwt jwt) { return UUID.fromString(jwt.getSubject()); }
}

@Configuration
class PracticeClockConfiguration {
    @Bean
    Clock interviewClock() { return Clock.systemUTC(); }
}
