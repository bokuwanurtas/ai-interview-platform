package kz.interviewplatform.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

@ConfigurationProperties("ai")
public record DemoSettings(Mode mode) {
    public enum Mode {
        MOCK
    }
}
