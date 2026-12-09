package kz.interviewplatform.dto;

import java.time.OffsetDateTime;
import java.util.List;

public final class QuotaDtos {
    private QuotaDtos() {}

    public record Feature(String feature, int limit, int used, int reserved) {}

    public record Entitlements(String planCode, OffsetDateTime windowStart, OffsetDateTime windowEnd, List<Feature> features) {}
}
