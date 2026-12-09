package kz.interviewplatform.security;

import java.util.List;
import org.springframework.boot.context.properties.ConfigurationProperties;

@ConfigurationProperties("auth")
public record AuthSettings(String jwtSecret, boolean localDemo, List<String> allowedOrigins) {
    public boolean allowsOrigin(String origin) {
        return origin != null && allowedOrigins != null && allowedOrigins.contains(origin);
    }
}
