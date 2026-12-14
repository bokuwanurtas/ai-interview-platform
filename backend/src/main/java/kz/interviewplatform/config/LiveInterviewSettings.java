package kz.interviewplatform.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

@ConfigurationProperties("ai.live")
public record LiveInterviewSettings(String baseUrl, String model, int gpuLayers) {}
