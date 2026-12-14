package kz.interviewplatform.services;

import java.net.http.HttpClient;
import java.time.Duration;
import java.util.Arrays;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import kz.interviewplatform.config.LiveInterviewSettings;
import kz.interviewplatform.dto.LiveInterviewDtos.TurnRequest;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.web.client.RestClient;

@Service
public class PracticeKnowledge {
    private static final Logger log = LoggerFactory.getLogger(PracticeKnowledge.class);
    private final JdbcClient jdbc;
    private final RestClient embeddings;
    private final boolean enabled;

    @com.fasterxml.jackson.annotation.JsonIgnoreProperties(ignoreUnknown = true)
    record Embeddings(float[][] embeddings) {}
    record Match(String question, double score) {}

    public PracticeKnowledge(LiveInterviewSettings settings, JdbcClient jdbc,
                             @Value("${ai.rag.enabled:false}") boolean enabled) {
        this.jdbc = jdbc;
        this.enabled = enabled;
        var factory = new JdkClientHttpRequestFactory(HttpClient.newBuilder()
                .connectTimeout(Duration.ofSeconds(2)).build());
        factory.setReadTimeout(Duration.ofSeconds(6));
        embeddings = RestClient.builder().baseUrl(settings.baseUrl()).requestFactory(factory).build();
    }

    static boolean technical(TurnRequest r) {
        return switch (r.industry().strip().toLowerCase(Locale.ROOT)) {
            case "it", "it и технологии", "software engineering", "technology" -> true;
            default -> false;
        };
    }

    List<String> interviewer(TurnRequest r) {
        return interviewer(r, null);
    }

    List<String> interviewer(TurnRequest r, InterviewPlan plan) {
        int turn = r.history().size();
        if (!enabled || turn < 3 || turn > 6 || (r.secondsLeft() != null && r.secondsLeft() < 105))
            return List.of();
        if (turn == 5) return retrieve(r, "team collaboration conflict disagreement feedback", "hr", "question");
        if (!technical(r) || (plan != null && turn == 6)) return List.of();
        if (plan != null && turn != 3) {
            if (plan.action() == InterviewPlan.Action.CHANGE || plan.action() == InterviewPlan.Action.CLARIFY)
                return List.of();
            var last = r.history().getLast();
            String focus = LocalInterviewer.clip(last.question(), 180) + " " + r.profession()
                    + " " + LocalInterviewer.clip(last.answer(), 170);
            return retrieve(r, focus, "software", "question", plan.depth() == InterviewPlan.Depth.BASIC);
        }
        String skills = r.profile() == null ? "" : r.profile().skills();
        String query = switch (turn) {
            case 3 -> skills + " " + r.profession() + " fundamentals " + r.jobDescription();
            case 4 -> r.history().getLast().answer() + " " + r.profession() + " practical problem";
            default -> r.profession() + " testing reliability quality assurance";
        };
        return retrieve(r, query, "software", "question", plan != null && plan.depth() == InterviewPlan.Depth.BASIC);
    }

    List<String> coach(TurnRequest r, String question) {
        if (!enabled || r.history().isEmpty()) return List.of();
        return retrieve(r, question, technical(r) && r.history().size() != 5 ? "software" : "hr", "coach");
    }

    List<String> feedback(TurnRequest r) {
        if (!enabled || r.history().size() < 4) return List.of();
        int index = Math.min(4, r.history().size() - 1);
        return retrieve(r, r.history().get(index).question(), technical(r) ? "software" : "hr", "feedback");
    }

    private List<String> retrieve(TurnRequest r, String query, String source, String role) {
        return retrieve(r, query, source, role, false);
    }

    private List<String> retrieve(TurnRequest r, String query, String source, String role, boolean basic) {
        long start = System.nanoTime();
        try {
            String input = query.substring(0, Math.min(query.length(), 480));
            var result = embeddings.post().uri("/api/embed").body(Map.of(
                    "model", "bge-m3", "input", List.of(input), "keep_alive", "15m",
                    "options", Map.of("num_gpu", 0, "num_ctx", 512)))
                    .retrieve().body(Embeddings.class);
            if (result == null || result.embeddings().length != 1 || result.embeddings()[0].length != 1024)
                throw new IllegalStateException("Unexpected embedding size");
            String vector = Arrays.toString(result.embeddings()[0]);
            boolean asking = role.equals("question");
            boolean beginner = r.level().equals("JUNIOR") || r.level().equals("INTERN");
            var hits = jdbc.sql("""
                    SELECT question, 1 - (embedding <=> cast(? as vector)) AS score
                    FROM practice_knowledge_bge_m3 WHERE source = ?
                    AND (NOT ? OR difficulty <> 'Hard')
                    ORDER BY score DESC, id LIMIT 6
                    """).params(vector, source, asking && (beginner || basic))
                    .query((rs, i) -> new Match(rs.getString(1), rs.getDouble(2))).list();
            var selected = hits.stream().filter(h -> h.score() >= (asking ? 0.42 : 0.56))
                    .filter(h -> !asking || r.history().stream().noneMatch(t ->
                            t.question().equalsIgnoreCase(h.question())))
                    .limit(asking ? 2 : 1)
                    .map(h -> asking ? h.question() : guidance(h.question()))
                    .toList();
            log.info("RAG role={} hits={} durationMs={}", role, selected.size(),
                    (System.nanoTime() - start) / 1000000);
            return selected;
        } catch (RuntimeException e) {
            log.warn("RAG unavailable for {} ({}), continuing without retrieval", role, e.getClass().getSimpleName());
            return List.of();
        }
    }

    // Original coaching cues. The imported datasets' unverified answer keys are never used.
    static String guidance(String question) {
        String q = question.toLowerCase(Locale.ROOT);
        String cue = "";
        if (q.contains("database index") || q.contains("indexing"))
            cue = "Discuss faster selective reads versus extra storage and write cost.";
        else if (q.contains("foreign key"))
            cue = "Explain referential integrity and give a parent-child example.";
        else if (q.contains("acid properties"))
            cue = "Explain atomicity, consistency, isolation and durability with a transaction example.";
        else if (q.contains("binary search on") || q.contains("binary search algorithm"))
            cue = "Mention sorted input, halving the search interval and logarithmic comparisons.";
        else if (q.contains("multi-threading"))
            cue = "Discuss concurrency and coordinating access to shared mutable state.";
        else if (q.contains("get and post"))
            cue = "Contrast safe retrieval with submitting data for processing.";
        else if (q.contains("restful"))
            cue = "Discuss resources, HTTP methods, status codes and stateless requests.";
        else if (q.contains("team") || q.contains("coworker"))
            cue = "Use a real situation, individual action and outcome only if supplied.";
        return cue.isEmpty() ? "Related topic: " + question.replace("?", ".") : cue;
    }
}
