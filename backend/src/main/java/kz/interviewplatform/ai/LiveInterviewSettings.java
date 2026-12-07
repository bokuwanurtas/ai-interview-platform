package kz.interviewplatform.ai;

import org.springframework.boot.context.properties.ConfigurationProperties;

@ConfigurationProperties("ai.live")
public record LiveInterviewSettings(String apiKey, String model) {}
