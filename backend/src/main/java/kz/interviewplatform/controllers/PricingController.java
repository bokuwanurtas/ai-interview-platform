package kz.interviewplatform.controllers;

import java.util.List;
import java.util.UUID;
import kz.interviewplatform.dto.PricingDtos.Plan;
import kz.interviewplatform.dto.QuotaDtos;
import kz.interviewplatform.services.PracticeQuota;
import kz.interviewplatform.services.PricingService;
import lombok.RequiredArgsConstructor;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequiredArgsConstructor
class PricingController {

    private final PricingService pricing;
    private final PracticeQuota quota;

    @GetMapping("/api/v1/plans")
    List<Plan> plans(@RequestParam(defaultValue = "") String audience) {
        return pricing.plans(audience);
    }

    @GetMapping("/api/v1/me/entitlements")
    QuotaDtos.Entitlements entitlements(@AuthenticationPrincipal Jwt jwt) {
        return quota.entitlements(UUID.fromString(jwt.getSubject()));
    }
}
