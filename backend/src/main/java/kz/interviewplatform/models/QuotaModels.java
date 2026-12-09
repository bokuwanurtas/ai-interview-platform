package kz.interviewplatform.models;

import java.time.OffsetDateTime;

public final class QuotaModels {
    private QuotaModels() {}

    public record Window(OffsetDateTime start, OffsetDateTime end) {}
}
