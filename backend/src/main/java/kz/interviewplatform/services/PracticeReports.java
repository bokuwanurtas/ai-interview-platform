package kz.interviewplatform.services;

import java.util.List;
import kz.interviewplatform.dto.PracticeReportDtos.Feedback;
import kz.interviewplatform.dto.PracticeReportDtos.Report;
import kz.interviewplatform.dto.PracticeReportDtos.Summary;
import kz.interviewplatform.models.PracticeModels;
import org.springframework.stereotype.Component;
import tools.jackson.databind.json.JsonMapper;

@Component
public class PracticeReports {

    private final JsonMapper mapper;

    PracticeReports(JsonMapper mapper) { this.mapper = mapper; }

    Report make(PracticeModels.Interview interview, List<PracticeModels.ReportTurn> turns, String statusOverride) {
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
