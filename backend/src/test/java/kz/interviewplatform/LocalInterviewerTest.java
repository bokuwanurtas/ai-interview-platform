package kz.interviewplatform;

import java.util.ArrayList;
import kz.interviewplatform.config.LiveInterviewSettings;
import kz.interviewplatform.dto.LiveInterviewDtos.*;
import kz.interviewplatform.services.LocalInterviewer;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfSystemProperty;
import tools.jackson.databind.json.JsonMapper;
import static org.junit.jupiter.api.Assertions.*;

class LocalInterviewerTest {
    @Test
    void openingAndEmptyProfileDoNotRequireModelAccess() {
        var service = new LocalInterviewer(new LiveInterviewSettings(
                "http://127.0.0.1:1", "interviewer", 0), new JsonMapper());
        var parsed = service.parse(new ResumeText("""
                ### Опыт работы
                Стажировка
                ### Проекты
                REST API
                ### Технические навыки
                Java, SQL
                ### Образование
                Университет
                ### Языки
                B1
                """));
        assertEquals(new Profile("Стажировка", "REST API", "Java, SQL", "Университет"), parsed);
        for (var language : java.util.List.of("ENGLISH", "RUSSIAN", "KAZAKH", "KAZAKH_RUSSIAN_MIXED")) {
            var input = new TurnRequest("IT", "Developer", "", language, "JUNIOR", 10,
                    java.util.List.of(), null, null);
            var start = service.respond(input);
            assertFalse(start.finished());
            assertFalse(start.text().isBlank());
            var error = assertThrows(ApiProblem.class, () -> service.suggest(
                    new Suggestion(input, start.text(), null)));
            assertEquals(400, error.getStatusCode().value());
        }
    }

    @Test
    @EnabledIfSystemProperty(named = "test.ollama", matches = "true")
    void interviewWithInstalledModel() {
        var service = new LocalInterviewer(new LiveInterviewSettings(
                "http://127.0.0.1:11434", "interviewer", 0), new JsonMapper());
        var profile = service.parse(new ResumeText("CS student. Project: library REST API using Java and PostgreSQL."));
        assertTrue(profile.toString().contains("Java"), profile.toString());
        var history = new ArrayList<Exchange>();
        for (int i = 0; i <= 8; i++) {
            var reply = service.respond(new TurnRequest("IT", "Java developer", "Spring Boot",
                    "ENGLISH", "JUNIOR", 10, history, profile, null));
            assertEquals(i == 8, reply.finished());
            assertFalse(reply.text().isBlank());
            assertTrue(history.stream().noneMatch(t -> t.question().equalsIgnoreCase(reply.text())));
            System.out.println(reply.text());
            if (i == 0) {
                var hint = service.suggest(new Suggestion(new TurnRequest("IT", "Java developer", "Spring Boot",
                        "ENGLISH", "JUNIOR", 10, history, profile, null), reply.text(), null));
                assertFalse(hint.text().isBlank());
                System.out.println(hint.text());
            }
            history.add(new Exchange(reply.text(), "I used Spring Boot for a REST API with PostgreSQL."));
        }
    }
}
