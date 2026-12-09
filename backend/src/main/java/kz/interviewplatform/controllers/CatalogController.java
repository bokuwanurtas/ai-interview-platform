package kz.interviewplatform.controllers;

import java.util.List;
import kz.interviewplatform.dto.CatalogDtos;
import kz.interviewplatform.services.CatalogService;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
class CatalogController {
    private final CatalogService catalog;

    CatalogController(CatalogService catalog) {
        this.catalog = catalog;
    }

    @GetMapping("/api/v1/catalog/specializations")
    List<CatalogDtos.Specialization> specializations() {
        return catalog.specializations();
    }

    @GetMapping("/api/v1/catalog/technologies")
    CatalogDtos.Page technologies(@RequestParam(defaultValue = "") String specialization,
                                     @RequestParam(defaultValue = "") String q,
                                     @RequestParam(defaultValue = "0") int page,
                                     @RequestParam(defaultValue = "20") int size) {
        return catalog.technologies(specialization, q, page, size);
    }
}
