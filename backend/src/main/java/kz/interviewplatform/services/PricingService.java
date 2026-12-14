package kz.interviewplatform.services;

import java.util.List;
import kz.interviewplatform.ApiProblem;
import kz.interviewplatform.dto.PricingDtos.Limit;
import kz.interviewplatform.dto.PricingDtos.Plan;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

/** Informational plan list. Paid plans are PLANNED only, there is no billing yet. */
@Service
public class PricingService {
    private static final List<String> AUDIENCES = List.of("", "CANDIDATE", "COMPANY");
    private static final List<Plan> PLANS = List.of(
            new Plan("FREE", 1, "CANDIDATE", 0, "KZT", "AVAILABLE", List.of(new Limit("PRACTICE_SESSION", PracticeQuota.LIMIT))),
            planned("PRO", "CANDIDATE", 2990, "PRACTICE_SESSION", 30),
            planned("PREMIUM", "CANDIDATE", 5990, "PRACTICE_SESSION", 60),
            planned("BUSINESS", "COMPANY", 19990, "COMPANY_SESSION", 30),
            planned("ENTERPRISE", "COMPANY", 49990, "COMPANY_SESSION", 100));

    public List<Plan> plans(String audience) {
        if (!AUDIENCES.contains(audience)) {
            throw new ApiProblem(HttpStatus.BAD_REQUEST, "VALIDATION_FAILED", "Unknown plan audience.");
        }
        return PLANS.stream().filter(plan -> audience.isEmpty() || audience.equals(plan.audience())).toList();
    }

    private static Plan planned(String code, String audience, long tenge, String feature, int limit) {
        return new Plan(code, 1, audience, tenge * 100, "KZT", "PLANNED", List.of(new Limit(feature, limit)));
    }
}
