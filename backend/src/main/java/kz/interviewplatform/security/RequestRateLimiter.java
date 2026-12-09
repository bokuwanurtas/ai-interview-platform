package kz.interviewplatform.security;

import java.time.Instant;
import java.util.HashMap;
import java.util.Map;
import kz.interviewplatform.ApiProblem;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;

@Component
public class RequestRateLimiter {
    private static final int MAX_KEYS = 10_000;
    private record Window(long expires, int count) {}
    private final Map<String, Window> windows = new HashMap<>();

    public synchronized void check(String key, int limit) {
        long now = Instant.now().getEpochSecond();
        var window = windows.get(key);
        if (window == null || now >= window.expires()) {
            if (windows.size() >= MAX_KEYS) {
                windows.values().removeIf(value -> value.expires() <= now);
                if (windows.size() >= MAX_KEYS && !windows.containsKey(key)) throw limited(60);
            }
            windows.put(key, new Window(now + 60, 1));
            return;
        }
        if (window.count() >= limit) throw limited(window.expires() - now);
        windows.put(key, new Window(window.expires(), window.count() + 1));
    }

    private ApiProblem limited(long retryAfter) {
        var error = new ApiProblem(HttpStatus.TOO_MANY_REQUESTS, "RATE_LIMITED", "Retry later.");
        error.getHeaders().set("Retry-After", Long.toString(retryAfter));
        return error;
    }
}
