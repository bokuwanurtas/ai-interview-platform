package kz.interviewplatform.controllers;

import java.util.List;
import kz.interviewplatform.dto.CatalogDtos;
import kz.interviewplatform.services.CatalogService;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequiredArgsConstructor
@RequestMapping("/api/v1/catalog")
class CatalogController {
    private final CatalogService catalog;

    @GetMapping("/specializations")
    List<CatalogDtos.Specialization> specializations() {
        return catalog.specializations();
    }

    @GetMapping("/technologies")
    CatalogDtos.Page technologies(@RequestParam(defaultValue = "") String specialization,
                                     @RequestParam(defaultValue = "") String q,
                                     @RequestParam(defaultValue = "0") int page,
                                     @RequestParam(defaultValue = "20") int size) {
        return catalog.technologies(specialization, q, page, size);
    }
}
