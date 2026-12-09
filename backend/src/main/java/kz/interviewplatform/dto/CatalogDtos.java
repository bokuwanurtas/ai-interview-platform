package kz.interviewplatform.dto;

import java.util.List;
import java.util.UUID;

public final class CatalogDtos {
    private CatalogDtos() {}

    public record Specialization(String code, String name) {}

    public record Technology(UUID id, String slug, String name, String category) {}

    public record Page(List<Technology> items, int page, int size, long total) {}
}
