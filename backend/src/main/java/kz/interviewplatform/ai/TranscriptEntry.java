package kz.interviewplatform.ai;

import jakarta.validation.constraints.Size;

import java.util.List;

/** One exchange of a spoken interview: what the AI interviewer said and what the candidate answered. */
public record TranscriptEntry(@Size(max = 4000) String interviewerText, @Size(max = 4000) String userText) {
    public static final int MAX_ENTRIES = 200;

    public TranscriptEntry {
        interviewerText = clean(interviewerText);
        userText = clean(userText);
    }

    public boolean hasAnswer() {
        return !userText.isBlank();
    }

    /** Plain text form used inside AI prompts. */
    public static String format(List<TranscriptEntry> transcript) {
        var text = new StringBuilder();
        for (var entry : transcript) {
            if (!entry.interviewerText().isBlank()) text.append("Interviewer: ").append(entry.interviewerText()).append('\n');
            if (!entry.userText().isBlank()) text.append("Candidate: ").append(entry.userText()).append('\n');
        }
        return text.toString();
    }

    private static String clean(String value) {
        if (value == null) return "";
        String stripped = value.strip();
        return stripped.length() > 4000 ? stripped.substring(0, 4000) : stripped;
    }
}
