package kz.interviewplatform.auth;

import org.springframework.boot.context.properties.ConfigurationProperties;

import java.util.List;

@ConfigurationProperties("auth")
public record AuthSettings(String jwtSecret, boolean localDemo, List<String> allowedOrigins) {
    boolean allowsOrigin(String origin) {
        return origin != null && allowedOrigins != null && allowedOrigins.contains(origin);
    }
}
