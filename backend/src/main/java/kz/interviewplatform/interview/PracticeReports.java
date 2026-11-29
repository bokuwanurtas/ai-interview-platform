package kz.interviewplatform.interview;

import org.springframework.stereotype.Component;
import tools.jackson.databind.json.JsonMapper;

import java.util.List;
import java.util.UUID;

@Component
class PracticeReports {
    record Feedback(UUID questionId, String status, Integer correctness, Integer completeness, Integer clarity,
                    Integer score, String feedback, List<String> missingConcepts, List<String> strengths,
                    String source, String rubricVersion, String modelId, String question, String answer) {}
    record Summary(List<String> strengths, List<String> nextSteps) {}
    record Report(UUID interviewId, String status, String finishReason, String reportLanguage, String source,
                  String rubricVersion, List<String> modelIds, int targetCount, int issuedCount, int answeredCount,
                  int skippedCount, int gradedCount, int unavailableCount, int notReachedCount,
                  Integer aggregateScore, int coverage, List<Feedback> feedback, Summary summary) {}

    private final JsonMapper mapper;

    PracticeReports(JsonMapper mapper) { this.mapper = mapper; }

    Report make(PracticeStore.Interview interview, List<PracticeStore.ReportTurn> turns, String statusOverride) {
        var feedback = turns.stream().filter(turn -> "SUBMITTED".equals(turn.status())).map(turn ->
                new Feedback(turn.id(), "UNAVAILABLE", null, null, null, null, null, List.of(), List.of(),
                        "MOCK", "practice-v1", null, turn.question(), turn.answer())).toList();
        int skipped = (int) turns.stream().filter(turn -> "SKIPPED".equals(turn.status())).count();
        int answered = feedback.size();
        return new Report(interview.id(), statusOverride != null ? statusOverride : answered > 0 ? "PARTIAL" : "READY", interview.finishReason(),
                interview.reportLanguage(), turns.isEmpty() ? null : "MOCK", "practice-v1", List.of(),
                interview.targetQuestions(), turns.size(), answered, skipped, 0, answered,
                interview.targetQuestions() - answered - skipped, null, 0, feedback,
                statusOverride == null ? new Summary(List.of(), nextSteps(interview.reportLanguage())) : null);
    }

    String serialize(Report report) { return mapper.writeValueAsString(report); }
    Report deserialize(String json) { return mapper.readValue(json, Report.class); }

    private static List<String> nextSteps(String language) {
        return switch (language) {
            case "ENGLISH" -> List.of("Practise a concrete example for one question.", "Explain a trade-off and how you would test your solution.");
            case "KAZAKH" -> List.of("Бір сұраққа нақты мысал дайындаңыз.", "Шешімнің шектеулерін және оны қалай тексеретініңізді түсіндіріңіз.");
            case "KAZAKH_RUSSIAN_MIXED" -> List.of("Бір сұраққа нақты пример дайындаңыз.", "Trade-off пен тексеру жолын түсіндіріңіз.");
            default -> List.of("Подготовьте конкретный пример для одного вопроса.", "Объясните компромисс и способ проверить решение.");
        };
    }
}
