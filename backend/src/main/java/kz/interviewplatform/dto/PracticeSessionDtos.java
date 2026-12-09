package kz.interviewplatform.dto;

import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;
import kz.interviewplatform.models.PracticeModels;

public final class PracticeSessionDtos {
    private PracticeSessionDtos() {}

    public record Session(UUID id, String kind, String mode, String language, String status, String processingState, int targetQuestions,
                   int answeredCount, int currentOrdinal, OffsetDateTime deadlineAt, Instant serverTime,
                   PracticeModels.Question currentQuestion, Object lastFeedback, String reportStatus) {}

    public record Mutation(Session session, boolean deadlineExceeded) {}

    public record HistoryItem(UUID id, String kind, String status, OffsetDateTime createdAt, OffsetDateTime finishedAt,
                       List<String> technologies) {}

    public record History(List<HistoryItem> items, int page, int size, long total) {}
}
