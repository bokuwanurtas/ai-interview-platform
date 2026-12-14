package kz.interviewplatform.services;

import java.util.Locale;
import java.util.Map;
import java.util.Set;
import kz.interviewplatform.dto.LiveInterviewDtos.TurnRequest;

// Rebuild from submitted exchanges on every request. No cross-session state.
record InterviewPlan(Action action, Depth depth) {
    enum Evidence { UNKNOWN, UNCLEAR, PARTIAL, SOLID, DETAILED, SKIP }
    enum Action { CHANGE, SIMPLIFY, CLARIFY, APPLY, PROBE }
    enum Depth { BASIC, STANDARD, STRETCH }

    static Map<String, Object> memory(TurnRequest r) {
        var history = r.history();
        var last = history.getLast();
        return Map.of("question", LocalInterviewer.clip(last.question(), 360),
                "answer", LocalInterviewer.clip(last.answer(), 1200),
                "previous", history.subList(Math.max(0, history.size()-3), history.size()-1).stream()
                        .map(t -> LocalInterviewer.clip(t.answer(), 180)).toList(),
                "level", r.level());
    }

    static boolean explicitSkip(String answer) {
        String normalized = answer.toLowerCase(Locale.ROOT).replaceAll("[’']", "")
                .replaceAll("[\\p{Punct}]+$", "").strip();
        return Set.of("i dont know", "i do not know", "skip", "no idea", "не знаю",
                "я не знаю", "пропустить", "білмеймін", "мен білмеймін").contains(normalized);
    }

    static boolean inventedNumber(String reply, TurnRequest r) {
        var numbers = java.util.regex.Pattern.compile("\\p{N}+(?:[.,]\\p{N}+)?[%kKmM]?");
        var supported = r.history().stream().flatMap(t -> numbers.matcher(t.answer()).results())
                .map(java.util.regex.MatchResult::group).collect(java.util.stream.Collectors.toSet());
        return numbers.matcher(reply).results().anyMatch(m -> !supported.contains(m.group()));
    }

    static InterviewPlan decide(TurnRequest r, Evidence evidence) {
        int turn = r.history().size();
        var last = r.history().getLast();
        if ((evidence == Evidence.SOLID || evidence == Evidence.DETAILED)
                && last.question().toLowerCase(Locale.ROOT).matches("(?s).*(?:\\bhow |\\bwhy |\\bкак |\\bпочему |\\bқалай |\\bнеге ).*")
                && last.answer().strip().split("\\s+").length <= 4)
            evidence = Evidence.PARTIAL;
        boolean beginner = Set.of("JUNIOR", "INTERN").contains(r.level());
        Depth depth = switch (evidence) {
            case SKIP, UNKNOWN, UNCLEAR -> Depth.BASIC;
            case DETAILED -> beginner ? Depth.STANDARD : Depth.STRETCH;
            default -> Depth.STANDARD;
        };
        // Anchor a new skill and teamwork between probes so no topic can monopolize the session.
        Action action = switch (turn) {
            case 3, 5 -> Action.CHANGE;
            default -> switch (evidence) {
                case SKIP -> Action.CHANGE;
                case UNKNOWN -> Action.SIMPLIFY;
                case UNCLEAR, PARTIAL -> Action.CLARIFY;
                case SOLID -> Action.APPLY;
                case DETAILED -> Action.PROBE;
            };
        };
        return new InterviewPlan(action, depth);
    }

    String instruction(String scheduled) {
        String focus = switch (action) {
            case CHANGE -> scheduled;
            case SIMPLIFY -> "Ask a simpler prerequisite question on the same topic. Do not supply the answer.";
            case CLARIFY -> "Ask for ONE missing concrete detail in the last answer, without assuming facts.";
            case APPLY -> "Build on one detail of the last answer with a realistic what-if question.";
            case PROBE -> "Ask about one trade-off or edge case directly tied to the last answer.";
        };
        return focus + switch (depth) {
            case BASIC -> " Use a short, accessible example and plain language.";
            case STANDARD -> " Keep the challenge within the stated experience level.";
            case STRETCH -> " Introduce one realistic constraint appropriate to this level.";
        };
    }
}
