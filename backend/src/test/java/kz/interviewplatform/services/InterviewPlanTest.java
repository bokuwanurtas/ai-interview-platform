package kz.interviewplatform.services;

import static org.junit.jupiter.api.Assertions.*;
import static kz.interviewplatform.services.InterviewPlan.*;
import com.sun.net.httpserver.HttpServer;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Map;
import kz.interviewplatform.config.LiveInterviewSettings;
import kz.interviewplatform.dto.LiveInterviewDtos.*;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfSystemProperty;
import tools.jackson.databind.json.JsonMapper;

class InterviewPlanTest {
    private TurnRequest request(int count, String level, String answer) {
        var history = new ArrayList<>(Collections.nCopies(count-1, new Exchange("What did you build?", "A store.")));
        history.add(new Exchange("How did you avoid overselling?", answer));
        return new TurnRequest("IT", "Java developer", "", "ENGLISH", level, 10, history, null, 300);
    }

    @Test void boundsAndTransitions() {
        var middle = request(4,"MIDDLE","I used locking to serialize updates.");
        assertTrue(inventedNumber("How did you handle 10k requests?",middle));
        assertEquals(Action.CLARIFY, decide(request(4,"MIDDLE","I used a database."),Evidence.SOLID).action());
        assertEquals(Action.CLARIFY, decide(middle,Evidence.PARTIAL).action());
        assertEquals(Action.APPLY, decide(middle,Evidence.SOLID).action());
        assertEquals(Action.SIMPLIFY, decide(middle,Evidence.UNKNOWN).action());
        assertEquals(Action.CHANGE, decide(middle,Evidence.SKIP).action());
        assertEquals(Depth.STRETCH, decide(middle,Evidence.DETAILED).depth());
        assertEquals(Depth.STANDARD, decide(request(2,"JUNIOR","x"),Evidence.DETAILED).depth());
        for (int count : new int[]{3,5})
            assertEquals(Action.CHANGE, decide(request(count,"MIDDLE","x"),Evidence.DETAILED).action());
        for (String s : new String[]{"I don’t know.", "Не знаю", "Білмеймін!"}) assertTrue(explicitSkip(s));
        assertFalse(explicitSkip("I don't know Redis but I used SQL."));
    }

    @Test void usesPlanAndFallsBackOnInvalidAnalysis() throws Exception {
        var mapper = new JsonMapper();
        var server = HttpServer.create(new InetSocketAddress("127.0.0.1",0),0);
        var prompts = new java.util.concurrent.CopyOnWriteArrayList<String>();
        server.createContext("/api/chat", exchange -> {
            var body = new String(exchange.getRequestBody().readAllBytes(),StandardCharsets.UTF_8);
            prompts.add(body);
            var content = body.contains("Classify only") ?
                    Map.of("evidence", prompts.size()==1 ? "DETAILED" : "INVALID") :
                    Map.of("speech","How would you handle a timeout?");
            byte[] bytes = mapper.writeValueAsBytes(Map.of("done",true,"message",
                    Map.of("content",mapper.writeValueAsString(content))));
            exchange.getResponseHeaders().add("Content-Type","application/json");
            exchange.sendResponseHeaders(200,bytes.length);
            try (var out = exchange.getResponseBody()) { out.write(bytes); }
        });
        server.start();
        try {
            var service = new LocalInterviewer(new LiveInterviewSettings(
                    "http://127.0.0.1:"+server.getAddress().getPort(),"test",0),mapper);
            var input = request(4,"MIDDLE","I locked rows to serialize updates.");
            service.respond(input);
            assertTrue(prompts.get(1).contains("trade-off"));
            service.respond(input);
            assertTrue(prompts.get(3).contains("day-to-day"));
            service.respond(request(4,"MIDDLE","Не знаю"));
            assertEquals(4, prompts.size());
        } finally { server.stop(0); }
    }

    @Test @EnabledIfSystemProperty(named="test.adaptive", matches="true")
    void installedModel() {
        var service = new LocalInterviewer(new LiveInterviewSettings(
                "http://127.0.0.1:11434","interviewer",0),new JsonMapper());
        for (String answer : new String[]{"I used PostgreSQL row locks to serialize inventory updates. This prevents concurrent sales but increases wait times.",
                "I used a database.", "I don't know."}) {
            var reply = service.respond(request(4,"MIDDLE",answer));
            System.out.println(reply.text());
            assertEquals(1,reply.text().chars().filter(c -> c=='?').count());
        }
    }
}
