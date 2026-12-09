package kz.interviewplatform.dto;

import java.util.List;
import java.util.UUID;

public final class PracticeReportDtos {
    private PracticeReportDtos() {}

    public record Feedback(UUID questionId, String status, Integer correctness, Integer completeness, Integer clarity,
                    Integer score, String feedback, List<String> missingConcepts, List<String> strengths,
                    String source, String rubricVersion, String modelId, String question, String answer) {}

    public record Summary(List<String> strengths, List<String> nextSteps) {}

    public record Report(UUID interviewId, String status, String finishReason, String reportLanguage, String source,
                  String rubricVersion, List<String> modelIds, int targetCount, int issuedCount, int answeredCount,
                  int skippedCount, int gradedCount, int unavailableCount, int notReachedCount,
                  Integer aggregateScore, int coverage, List<Feedback> feedback, Summary summary) {}
}
