package kz.interviewplatform.ai;

import org.springframework.boot.context.properties.ConfigurationProperties;

@ConfigurationProperties("ai.evaluation")
public record EvaluationSettings(String model) {}
