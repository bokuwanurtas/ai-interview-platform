package kz.interviewplatform.services;

import java.util.Collections;
import kz.interviewplatform.config.LiveInterviewSettings;
import kz.interviewplatform.dto.LiveInterviewDtos.Exchange;
import kz.interviewplatform.dto.LiveInterviewDtos.TurnRequest;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;

class PracticeKnowledgeTest {
    private static TurnRequest turn(String industry, int count) {
        return new TurnRequest(industry, "Developer", "", "ENGLISH", "JUNIOR", 10,
                Collections.nCopies(count, new Exchange("Question", "My answer")), null, 500);
    }

    @Test
    void skipsIntroductionAndKeepsUnrelatedProfessionsOutOfSoftwareRetrieval() {
        var retrieval = new PracticeKnowledge(new LiveInterviewSettings("http://127.0.0.1:1", "interviewer", 0),
                null, true);
        assertFalse(PracticeKnowledge.technical(turn("Здравоохранение", 3)));
        assertTrue(PracticeKnowledge.technical(turn("IT и технологии", 3)));
        assertTrue(retrieval.interviewer(turn("Здравоохранение", 3)).isEmpty());
        assertTrue(retrieval.coach(turn("IT", 0), "Introduce yourself").isEmpty());
        assertTrue(retrieval.interviewer(turn("IT", 1)).isEmpty());
    }

    @Test
    void feedbackOmitsDanglingExerciseHeading() {
        assertEquals("Compare two indexes.", LocalInterviewer.completeTip("Compare two indexes. Exercise:"));
    }

    @Test
    void missingEmbedderDoesNotBreakPractice() {
        var retrieval = new PracticeKnowledge(new LiveInterviewSettings("http://127.0.0.1:1", "interviewer", 0),
                null, true);
        assertTrue(retrieval.interviewer(turn("IT", 3)).isEmpty());
        assertTrue(PracticeKnowledge.guidance("How does indexing improve database query performance?")
                .contains("write cost"));
    }
}
