package kz.interviewplatform.services;

import static org.junit.jupiter.api.Assertions.assertThrows;

import java.util.UUID;
import kz.interviewplatform.ApiProblem;
import kz.interviewplatform.dto.PracticeDtos.Answer;
import org.junit.jupiter.api.Test;

/** Validation runs before any session lookup, so no services are needed for these cases. */
class InterviewActionsTest {
    private final InterviewActions actions = new InterviewActions(null, null);
    private final UUID id = UUID.randomUUID();

    @Test
    void rejectsBlankOversizedAndNulAnswers() {
        for (String text : new String[]{"   \n\t", "a".repeat(4001), "ok\0bad"}) {
            assertThrows(ApiProblem.class, () -> actions.answer(id, id, id, new Answer(id, text)), text.length() + "");
        }
    }

    @Test
    void finishRequiresConfirmation() {
        assertThrows(ApiProblem.class, () -> actions.finish(id, id, id, false));
    }
}
