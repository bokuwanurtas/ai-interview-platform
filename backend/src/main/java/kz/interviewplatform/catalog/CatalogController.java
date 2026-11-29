package kz.interviewplatform.catalog;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

@RestController
class CatalogController {
    private final CatalogService catalog;

    CatalogController(CatalogService catalog) {
        this.catalog = catalog;
    }

    @GetMapping("/api/v1/catalog/specializations")
    List<CatalogService.Specialization> specializations() {
        return catalog.specializations();
    }

    @GetMapping("/api/v1/catalog/technologies")
    CatalogService.Page technologies(@RequestParam(defaultValue = "") String specialization,
                                     @RequestParam(defaultValue = "") String q,
                                     @RequestParam(defaultValue = "0") int page,
                                     @RequestParam(defaultValue = "20") int size) {
        return catalog.technologies(specialization, q, page, size);
    }
}
