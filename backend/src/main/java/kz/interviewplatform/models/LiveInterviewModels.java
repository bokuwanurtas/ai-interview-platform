package kz.interviewplatform.models;

public final class LiveInterviewModels {
    private LiveInterviewModels() {}

    public record InterviewContext(String industry, String profession, String jobDescription, String language,
                            String level, int durationMinutes) {}
}
