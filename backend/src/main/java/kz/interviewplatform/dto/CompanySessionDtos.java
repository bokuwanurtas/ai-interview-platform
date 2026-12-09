package kz.interviewplatform.dto;

import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.UUID;

public final class CompanySessionDtos {
    private CompanySessionDtos() {}

    public record Question(UUID id, int ordinal, String text, String technology, String topic, String source) {}

    public record Session(UUID id, String kind, String mode, String language, String status, String processingState,
                          int targetQuestions, int answeredCount, int currentOrdinal, OffsetDateTime deadlineAt,
                          Instant serverTime, Question currentQuestion, Object lastFeedback, String reportStatus) {}

    public record Mutation(Session session, boolean deadlineExceeded) {}

    public record Turn(UUID questionId, int ordinal, String question, String status, String answer, OffsetDateTime submittedAt) {}

    public record Submission(UUID id, UUID vacancyId, String status, UUID candidateId, OffsetDateTime finishedAt,
                      int answeredCount, int skippedCount, OffsetDateTime reviewedAt) {}

    public record Review(UUID id, UUID vacancyId, String status, UUID candidateId, OffsetDateTime finishedAt,
                  int answeredCount, int skippedCount, OffsetDateTime reviewedAt, List<Turn> transcript, List<Note> notes) {}

    public record CandidateTranscript(UUID id, UUID vacancyId, String status, OffsetDateTime finishedAt, List<Turn> transcript) {}

    public record Note(UUID id, UUID reviewerId, String note, OffsetDateTime createdAt) {}

    public record Page(List<Submission> items, int page, int size, long total) {}
}
