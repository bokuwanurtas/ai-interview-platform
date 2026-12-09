package kz.interviewplatform.models;

import java.time.OffsetDateTime;
import java.util.UUID;

public final class PracticeModels {
    private PracticeModels() {}

    public record Interview(UUID id, UUID candidateId, String mode, String status, String language,
                     String level, int targetQuestions, int durationSeconds, int currentOrdinal,
                     OffsetDateTime deadlineAt, String reportLanguage, String finishReason) {}

    public record Question(UUID id, int ordinal, String text, String technology, String topic, String source) {}

    public record Technology(UUID id, String label) {}

    public record ReportTurn(UUID id, String question, String status, String answer) {}

    public record HistoryRow(UUID id, String kind, String status, OffsetDateTime createdAt, OffsetDateTime finishedAt) {}
}
