package kz.interviewplatform.links;

import jakarta.annotation.PreDestroy;
import kz.interviewplatform.ai.InterviewEvaluator;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

import java.util.UUID;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** Scores completed link interviews in the background so the candidate does not wait (and never sees it). */
@Component
class LinkEvaluations {
    private static final Logger log = LoggerFactory.getLogger(LinkEvaluations.class);

    private final InterviewLinks links;
    private final InterviewEvaluator evaluator;
    private final ExecutorService executor = Executors.newFixedThreadPool(2);

    LinkEvaluations(InterviewLinks links, InterviewEvaluator evaluator) {
        this.links = links;
        this.evaluator = evaluator;
    }

    void schedule(UUID attemptId) {
        executor.submit(() -> run(attemptId));
    }

    /** Retries attempts whose evaluation failed or was lost (for example after a backend restart). */
    void retryMissing(UUID linkId) {
        links.unevaluated(linkId).forEach(this::schedule);
    }

    private void run(UUID attemptId) {
        var input = links.claimForEvaluation(attemptId);
        if (input == null) return;
        try {
            links.saveEvaluation(attemptId, evaluator.evaluate(input.context(), input.transcript()));
        } catch (RuntimeException failure) {
            log.warn("Evaluation of link attempt {} failed: {}", attemptId, failure.getClass().getSimpleName());
            links.evaluationFailed(attemptId);
        }
    }

    @PreDestroy
    void stop() {
        executor.shutdown();
    }
}
