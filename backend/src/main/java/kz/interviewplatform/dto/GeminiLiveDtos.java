package kz.interviewplatform.dto;

import java.util.Map;

public final class GeminiLiveDtos {
    private GeminiLiveDtos() {}

    public record Token(String name, String expireTime, String newSessionExpireTime, Map<String, Object> setup) {}
}
