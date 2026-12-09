package kz.interviewplatform.controllers;

import java.util.List;
import java.util.UUID;
import kz.interviewplatform.ApiProblem;
import kz.interviewplatform.dto.PricingDtos.Limit;
import kz.interviewplatform.dto.PricingDtos.Plan;
import kz.interviewplatform.dto.QuotaDtos;
import kz.interviewplatform.services.PracticeQuota;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
class PricingController {

    private static final List<Plan> PLANS = List.of(
            new Plan("FREE", 1, "CANDIDATE", 0, "KZT", "AVAILABLE", List.of(new Limit("PRACTICE_SESSION", PracticeQuota.LIMIT))),
            planned("PRO", "CANDIDATE", 2990, "PRACTICE_SESSION", 30),
            planned("PREMIUM", "CANDIDATE", 5990, "PRACTICE_SESSION", 60),
            planned("BUSINESS", "COMPANY", 19990, "COMPANY_SESSION", 30),
            planned("ENTERPRISE", "COMPANY", 49990, "COMPANY_SESSION", 100));
    private final PracticeQuota quota;

    PricingController(PracticeQuota quota) { this.quota = quota; }

    @GetMapping("/api/v1/plans")
    List<Plan> plans(@RequestParam(defaultValue = "") String audience) {
        if (!List.of("", "CANDIDATE", "COMPANY").contains(audience)) {
            throw new ApiProblem(HttpStatus.BAD_REQUEST, "VALIDATION_FAILED", "Unknown plan audience.");
        }
        return PLANS.stream().filter(plan -> audience.isEmpty() || audience.equals(plan.audience())).toList();
    }

    @GetMapping("/api/v1/me/entitlements")
    QuotaDtos.Entitlements entitlements(@AuthenticationPrincipal Jwt jwt) {
        return quota.entitlements(UUID.fromString(jwt.getSubject()));
    }

    private static Plan planned(String code, String audience, long tenge, String feature, int limit) {
        return new Plan(code, 1, audience, tenge * 100, "KZT", "PLANNED", List.of(new Limit(feature, limit)));
    }
}
