package kz.interviewplatform.models;

public final class QuestionModels {
    private QuestionModels() {}

    public record Prompt(String text, String topic) {}
}
