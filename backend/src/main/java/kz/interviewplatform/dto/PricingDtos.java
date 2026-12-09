package kz.interviewplatform.dto;

import java.util.List;

public final class PricingDtos {
    private PricingDtos() {}

    public record Limit(String feature, int limit) {}

    public record Plan(String planCode, int version, String audience, long priceMinor, String currency,
                String availability, List<Limit> features) {}
}
