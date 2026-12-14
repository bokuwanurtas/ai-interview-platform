package kz.interviewplatform.services;

import java.nio.charset.StandardCharsets;
import java.util.UUID;
import kz.interviewplatform.ApiProblem;
import kz.interviewplatform.dto.PracticeDtos.Answer;
import kz.interviewplatform.dto.PracticeDtos.Skip;
import kz.interviewplatform.dto.PracticeSessionDtos;
import lombok.RequiredArgsConstructor;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

/**
 * Shared interview routes. A session id belongs either to a private practice or to a company interview.
 * The two stay in separate services and tables, this class only picks the right one for the caller.
 */
@Service
@RequiredArgsConstructor
public class InterviewActions {
    private static final int MAX_CHARS = 8000;
    private static final int MAX_CODE_POINTS = 4000;

    private final PracticeService practice;
    private final CompanySessions company;

    public Object get(UUID owner, UUID id) {
        return company.owns(owner, id) ? company.get(owner, id) : practice.get(owner, id);
    }

    public Object start(UUID owner, UUID id, UUID key) {
        if (company.owns(owner, id)) return corporate(owner, id, key, "START", null, null);
        return checkDeadline(practice.start(owner, id, key));
    }

    public Object answer(UUID owner, UUID id, UUID key, Answer answer) {
        requireValidText(answer.text());
        if (company.owns(owner, id)) return corporate(owner, id, key, "ANSWER", answer.questionId(), answer.text());
        return checkDeadline(practice.answer(owner, id, key, answer));
    }

    public Object skip(UUID owner, UUID id, UUID key, Skip request) {
        if (company.owns(owner, id)) return corporate(owner, id, key, "SKIP", request.questionId(), null);
        return checkDeadline(practice.skip(owner, id, key, request.questionId()));
    }

    public Object finish(UUID owner, UUID id, UUID key, boolean confirmed) {
        if (!confirmed) throw new ApiProblem(HttpStatus.BAD_REQUEST, "CONFIRMATION_REQUIRED", "Confirm finish.");
        if (company.owns(owner, id)) return corporate(owner, id, key, "FINISH", null, null);
        return checkDeadline(practice.end(owner, id, key, false));
    }

    public Object cancel(UUID owner, UUID id, UUID key) {
        if (company.owns(owner, id)) return corporate(owner, id, key, "CANCEL", null, null);
        return checkDeadline(practice.end(owner, id, key, true));
    }

    private Object corporate(UUID owner, UUID id, UUID key, String operation, UUID question, String text) {
        var result = company.mutate(owner, id, key, operation, question, text);
        if (result.deadlineExceeded()) throw deadlineExceeded();
        return result.session();
    }

    private static PracticeSessionDtos.Session checkDeadline(PracticeSessionDtos.Mutation result) {
        if (result.deadlineExceeded()) throw deadlineExceeded();
        return result.session();
    }

    private static void requireValidText(String text) {
        if (text.length() > MAX_CHARS || text.codePointCount(0, text.length()) > MAX_CODE_POINTS
                || text.indexOf(0) >= 0 || !StandardCharsets.UTF_8.newEncoder().canEncode(text)
                || text.codePoints().allMatch(cp -> Character.isWhitespace(cp) || Character.isSpaceChar(cp))) {
            throw new ApiProblem(HttpStatus.BAD_REQUEST, "VALIDATION_FAILED", "Invalid answer text.");
        }
    }

    private static ApiProblem deadlineExceeded() {
        return new ApiProblem(HttpStatus.CONFLICT, "DEADLINE_EXCEEDED", "The interview deadline has passed.");
    }
}
