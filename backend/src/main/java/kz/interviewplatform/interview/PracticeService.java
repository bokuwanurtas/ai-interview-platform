package kz.interviewplatform.interview;

import kz.interviewplatform.ApiProblem;
import kz.interviewplatform.RequestRateLimiter;
import kz.interviewplatform.billing.PracticeQuota;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Clock;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.HexFormat;
import java.util.LinkedHashMap;
import java.util.Locale;
import java.util.List;
import java.util.UUID;

@Service
class PracticeService {
    record Session(UUID id, String kind, String mode, String language, String status, String processingState, int targetQuestions,
                   int answeredCount, int currentOrdinal, OffsetDateTime deadlineAt, Instant serverTime,
                   PracticeStore.Question currentQuestion, Object lastFeedback, String reportStatus) {}
    record Mutation(Session session, boolean deadlineExceeded) {}

    private final PracticeQuota quota;
    private final PracticeReports reports;
    private final PracticeStore store;
    private final MockQuestions mock;
    private final Clock clock;
    private final RequestRateLimiter limiter;

    PracticeService(PracticeStore store, MockQuestions mock, Clock clock, RequestRateLimiter limiter, PracticeReports reports, PracticeQuota quota) {
        this.quota = quota;
        this.reports = reports;
        this.store = store;
        this.mock = mock;
        this.clock = clock;
        this.limiter = limiter;
    }

    @Transactional
    public Session create(UUID owner, PracticeController.Config config) {
        int target = config.questionCount() == null ? 5 : config.questionCount();
        int duration = config.durationSeconds() == null ? 900 : config.durationSeconds();
        if (duration != 600 && duration != 900) throw invalid();
        if (!store.activeSpecialization(config.specialization())) {
            throw new ApiProblem(HttpStatus.UNPROCESSABLE_CONTENT, "UNSUPPORTED_CONFIGURATION", "Unknown specialization.");
        }

        var technologies = new LinkedHashMap<String, PracticeStore.Technology>();
        for (var input : config.technologies()) {
            String label = normalizeLabel(input.label());
            if (input.catalogId() != null) {
                label = store.catalogLabel(input.catalogId()).orElseThrow(PracticeService::invalid);
            }
            technologies.putIfAbsent(label.toLowerCase(Locale.ROOT), new PracticeStore.Technology(input.catalogId(), label));
        }
        var id = UUID.randomUUID();
        String reportLanguage = config.reportLanguage() == null ? config.language().name() : config.reportLanguage().name();
        store.create(id, owner, config, reportLanguage, target, duration);
        int ordinal = 1;
        for (var entry : technologies.entrySet()) {
            store.addTechnology(id, entry.getValue(), entry.getKey(), ordinal++);
        }
        return view(lock(id, owner), clock.instant(), true);
    }

    @Transactional
    public Session get(UUID owner, UUID id) {
        var interview = lock(id, owner);
        Instant now = clock.instant();
        if (expire(interview, now)) interview = lock(id, owner);
        return view(interview, now, true);
    }

    @Transactional
    public Mutation start(UUID owner, UUID id, UUID key) {
        var interview = lock(id, owner);
        Instant now = clock.instant();
        boolean expired = expire(interview, now);
        if (expired) interview = lock(id, owner);
        String keyHash = hash(key.toString());
        String requestHash = hash("");
        if (replay(interview, "START", keyHash, requestHash, now)) {
            return new Mutation(view(interview, now, true), false);
        }
        if (expired || "EXPIRED".equals(interview.status())) return new Mutation(null, true);
        if (!"CREATED".equals(interview.status())) throw conflict("INVALID_STATE");
        limiter.check("practice-start:" + owner, 5);
        quota.consume(owner, id, now);
        issue(interview, 1, false);
        store.start(id, now, interview.durationSeconds());
        store.remember(interview, "START", keyHash, requestHash, now);
        return new Mutation(view(lock(id, owner), now, true), false);
    }

    @Transactional
    public Mutation answer(UUID owner, UUID id, UUID key, PracticeController.Answer input) {
        var interview = lock(id, owner);
        Instant now = clock.instant();
        boolean expired = expire(interview, now);
        if (expired) interview = lock(id, owner);
        String keyHash = hash(key.toString());
        String requestHash = hash(input.questionId() + ":" + input.text());
        // Expiry must commit even when the submitted idempotency key conflicts.
        if (expired) {
            boolean knownRequest = store.previous(interview, "ANSWER", keyHash, now).filter(requestHash::equals).isPresent();
            return knownRequest ? new Mutation(view(interview, now, false), false) : new Mutation(null, true);
        }
        if (replay(interview, "ANSWER", keyHash, requestHash, now)) {
            return new Mutation(view(interview, now, false), false);
        }
        var previous = store.answer(id, input.questionId());
        if (previous.isPresent()) {
            if (!previous.get().equals(input.text())) throw conflict("ANSWER_CONFLICT");
            store.remember(interview, "ANSWER", keyHash, requestHash, now);
            return new Mutation(view(interview, now, false), false);
        }
        if ("EXPIRED".equals(interview.status())) return new Mutation(null, true);
        if (!"IN_PROGRESS".equals(interview.status())
                || !store.question(id, interview.currentOrdinal()).id().equals(input.questionId())) {
            throw conflict("INVALID_STATE");
        }
        limiter.check("practice-answer:" + owner, 20);
        store.addAnswer(interview, input.questionId(), input.text(), now);
        if (interview.currentOrdinal() == interview.targetQuestions()) {
            store.finish(id, "COMPLETED", "ALL_QUESTIONS", now);
        } else {
            int next = interview.currentOrdinal() + 1;
            boolean askForExample = "PRACTICE".equals(interview.mode()) && input.text().strip().codePoints().count() < 40;
            issue(interview, next, askForExample);
            store.advance(id, next, now);
        }
        store.remember(interview, "ANSWER", keyHash, requestHash, now);
        return new Mutation(view(lock(id, owner), now, false), false);
    }

    record HistoryItem(UUID id, String kind, String status, OffsetDateTime createdAt, OffsetDateTime finishedAt,
                       List<String> technologies) {}
    record History(List<HistoryItem> items, int page, int size, long total) {}

    @Transactional
    public History history(UUID owner, String kind, String status, String tech, int page, int size) {
        if (page < 0 || size < 1 || size > 100 || tech.length() > 60
                || !List.of("", "PRACTICE", "COMPANY").contains(kind)
                || !List.of("", "CREATED", "IN_PROGRESS", "COMPLETED", "EXPIRED", "CANCELLED").contains(status)) throw invalid();
        if (!"PRACTICE".equals(kind)) store.expireCompanyOwned(owner, clock.instant());
        if (!"COMPANY".equals(kind)) store.expireOwned(owner, clock.instant());
        String query = tech.strip().toLowerCase(Locale.ROOT);
        var rows = store.history(owner, kind, status, query, size, (long) page * size).stream()
                .map(row -> new HistoryItem(row.id(), row.kind(), row.status(), row.createdAt(), row.finishedAt(),
                        "COMPANY".equals(row.kind()) ? store.companyLabels(owner, row.id()) : store.labels(row.id()))).toList();
        return new History(rows, page, size, store.historyCount(owner, kind, status, query));
    }

    @Transactional
    public PracticeReports.Report report(UUID owner, UUID id) {
        var interview = lock(id, owner);
        if (expire(interview, clock.instant())) interview = lock(id, owner);
        if (!terminal(interview)) return reports.make(interview, List.of(), "PENDING");
        var snapshot = store.report(id);
        if (snapshot.isPresent()) return reports.deserialize(snapshot.get());
        var report = reports.make(interview, store.turns(id), null);
        store.saveReport(id, reports.serialize(report));
        return report;
    }

    @Transactional
    public Mutation skip(UUID owner, UUID id, UUID key, UUID question) {
        var interview = lock(id, owner);
        Instant now = clock.instant();
        boolean expired = expire(interview, now);
        if (expired) interview = lock(id, owner);
        String keyHash = hash(key.toString());
        String requestHash = hash(question.toString());
        if (expired && store.previous(interview, "SKIP", keyHash, now).filter(requestHash::equals).isEmpty()) {
            return new Mutation(null, true);
        }
        if (replay(interview, "SKIP", keyHash, requestHash, now)) return new Mutation(view(interview, now, false), false);
        if ("EXPIRED".equals(interview.status())) return new Mutation(null, true);
        if (!"IN_PROGRESS".equals(interview.status())
                || !store.question(id, interview.currentOrdinal()).id().equals(question)) throw conflict("INVALID_STATE");
        limiter.check("practice-answer:" + owner, 20);
        store.skip(interview, question, now);
        if (interview.currentOrdinal() == interview.targetQuestions()) {
            store.finish(id, "COMPLETED", "ALL_QUESTIONS", now);
        } else {
            int next = interview.currentOrdinal() + 1;
            issue(interview, next, false);
            store.advance(id, next, now);
        }
        store.remember(interview, "SKIP", keyHash, requestHash, now);
        return new Mutation(view(lock(id, owner), now, false), false);
    }

    @Transactional
    public Mutation end(UUID owner, UUID id, UUID key, boolean cancel) {
        var interview = lock(id, owner);
        Instant now = clock.instant();
        if (expire(interview, now)) return new Mutation(null, true);
        String route = cancel ? "CANCEL" : "FINISH";
        String keyHash = hash(key.toString());
        String requestHash = hash("");
        if (replay(interview, route, keyHash, requestHash, now)) return new Mutation(view(interview, now, false), false);
        if ("EXPIRED".equals(interview.status())) return new Mutation(null, true);
        if (!"IN_PROGRESS".equals(interview.status()) && !(cancel && "CREATED".equals(interview.status()))) {
            throw conflict("INVALID_STATE");
        }
        store.finish(id, cancel ? "CANCELLED" : "COMPLETED", cancel ? "CANCELLED" : "EARLY_FINISH", now);
        store.remember(interview, route, keyHash, requestHash, now);
        return new Mutation(view(lock(id, owner), now, false), false);
    }

    private String reportStatus(PracticeStore.Interview interview) {
        if (!terminal(interview)) return null;
        return store.report(interview.id()).map(reports::deserialize).map(PracticeReports.Report::status).orElse("PENDING");
    }

    private static boolean terminal(PracticeStore.Interview interview) {
        return List.of("COMPLETED", "EXPIRED", "CANCELLED").contains(interview.status());
    }

    @Transactional
    public void delete(UUID owner, UUID id) {
        var interview = lock(id, owner);
        Instant now = clock.instant();
        if (!terminal(interview) && !expire(interview, now)) throw conflict("INVALID_STATE");
        store.hide(id, owner, now);
    }

    private boolean expire(PracticeStore.Interview interview, Instant now) {
        if (!"IN_PROGRESS".equals(interview.status()) || now.isBefore(interview.deadlineAt().toInstant())) return false;
        store.finish(interview.id(), "EXPIRED", "DEADLINE", now);
        return true;
    }

    private PracticeStore.Interview lock(UUID id, UUID owner) {
        return store.lock(id, owner).orElseThrow(() -> new ApiProblem(
                HttpStatus.NOT_FOUND, "INTERVIEW_NOT_FOUND", "Interview not found."));
    }

    private Session view(PracticeStore.Interview interview, Instant now, boolean includeQuestion) {
        var question = includeQuestion && "IN_PROGRESS".equals(interview.status())
                ? store.question(interview.id(), interview.currentOrdinal()) : null;
        return new Session(interview.id(), "PRACTICE", interview.mode(), interview.language(), interview.status(), "IDLE",
                interview.targetQuestions(), store.answered(interview.id()), interview.currentOrdinal(),
                interview.deadlineAt(), now, question, null, reportStatus(interview));
    }

    private void issue(PracticeStore.Interview interview, int ordinal, boolean askForExample) {
        var labels = store.labels(interview.id());
        String label = labels.get((ordinal - 1) % labels.size());
        String difficulty = switch (interview.level()) {
            case "SENIOR" -> "HARD";
            case "MIDDLE" -> "MEDIUM";
            default -> "EASY";
        };
        store.addQuestion(interview.id(), ordinal, mock.question(interview.language(), label, ordinal, askForExample), label, difficulty);
    }

    private boolean replay(PracticeStore.Interview interview, String route, String keyHash, String requestHash,
                           Instant now) {
        var previous = store.previous(interview, route, keyHash, now);
        if (previous.isEmpty()) return false;
        if (!previous.get().equals(requestHash)) throw conflict("IDEMPOTENCY_CONFLICT");
        return true;
    }

    private static String normalizeLabel(String label) {
        if (label.codePoints().anyMatch(Character::isISOControl)
                || !StandardCharsets.UTF_8.newEncoder().canEncode(label)) throw invalid();
        String normalized = label.replaceAll("(?U)\\s+", " ").strip();
        int count = normalized.codePointCount(0, normalized.length());
        if (count < 1 || count > 60) throw invalid();
        return normalized;
    }

    private static String hash(String value) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256")
                    .digest(value.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException ex) { throw new IllegalStateException(ex); }
    }

    private static ApiProblem invalid() {
        return new ApiProblem(HttpStatus.BAD_REQUEST, "VALIDATION_FAILED", "Invalid practice configuration.");
    }

    private static ApiProblem conflict(String code) {
        return new ApiProblem(HttpStatus.CONFLICT, code, "Interview state conflicts with the request.");
    }
}
