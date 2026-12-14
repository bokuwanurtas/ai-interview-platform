package kz.interviewplatform.controllers;

import jakarta.validation.Valid;
import java.net.URI;
import java.util.UUID;
import kz.interviewplatform.dto.PracticeDtos.Answer;
import kz.interviewplatform.dto.PracticeDtos.Config;
import kz.interviewplatform.dto.PracticeDtos.Finish;
import kz.interviewplatform.dto.PracticeDtos.Skip;
import kz.interviewplatform.dto.PracticeReportDtos;
import kz.interviewplatform.dto.PracticeSessionDtos;
import kz.interviewplatform.services.InterviewActions;
import kz.interviewplatform.services.PracticeService;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;

@RestController
@RequiredArgsConstructor
class PracticeController {

    private final PracticeService practice;
    private final InterviewActions interviews;

    @PostMapping("/api/v1/practice/interviews")
    ResponseEntity<PracticeSessionDtos.Session> create(@AuthenticationPrincipal Jwt jwt, @Valid @RequestBody Config config) {
        var session = practice.create(owner(jwt), config);
        return ResponseEntity.created(URI.create("/api/v1/interviews/" + session.id())).body(session);
    }

    @GetMapping("/api/v1/interviews/{id}")
    Object get(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        return interviews.get(owner(jwt), id);
    }

    @PostMapping("/api/v1/interviews/{id}/start")
    Object start(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id,
                 @RequestHeader("Idempotency-Key") UUID key) {
        return interviews.start(owner(jwt), id, key);
    }

    @PostMapping("/api/v1/interviews/{id}/answers")
    ResponseEntity<Object> answer(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id,
                                  @RequestHeader("Idempotency-Key") UUID key, @Valid @RequestBody Answer answer) {
        return ResponseEntity.accepted().body(interviews.answer(owner(jwt), id, key, answer));
    }

    @PostMapping("/api/v1/interviews/{id}/skip")
    ResponseEntity<Object> skip(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id,
                                @RequestHeader("Idempotency-Key") UUID key, @Valid @RequestBody Skip request) {
        return ResponseEntity.accepted().body(interviews.skip(owner(jwt), id, key, request));
    }

    @PostMapping("/api/v1/interviews/{id}/finish")
    Object finish(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id,
                  @RequestHeader("Idempotency-Key") UUID key, @RequestBody Finish request) {
        return interviews.finish(owner(jwt), id, key, request.confirm());
    }

    @PostMapping("/api/v1/interviews/{id}/cancel")
    Object cancel(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id,
                  @RequestHeader("Idempotency-Key") UUID key) {
        return interviews.cancel(owner(jwt), id, key);
    }

    @GetMapping("/api/v1/interviews/{id}/report")
    PracticeReportDtos.Report report(@AuthenticationPrincipal Jwt jwt, @PathVariable UUID id) {
        return practice.report(owner(jwt), id);
    }

    @GetMapping("/api/v1/me/interviews")
    PracticeSessionDtos.History history(@AuthenticationPrincipal Jwt jwt,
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

    private static UUID owner(Jwt jwt) { return UUID.fromString(jwt.getSubject()); }
}
