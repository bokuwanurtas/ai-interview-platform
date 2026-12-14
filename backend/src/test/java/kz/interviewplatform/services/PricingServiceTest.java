package kz.interviewplatform.services;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import kz.interviewplatform.ApiProblem;
import org.junit.jupiter.api.Test;

class PricingServiceTest {
    private final PricingService pricing = new PricingService();

    @Test
    void emptyAudienceReturnsAllPlansAndFilterKeepsOnlyThatAudience() {
        assertEquals(5, pricing.plans("").size());
        var company = pricing.plans("COMPANY");
        assertEquals(2, company.size());
        assertTrue(company.stream().allMatch(plan -> plan.audience().equals("COMPANY")));
    }

    @Test
    void unknownAudienceIsRejected() {
        assertThrows(ApiProblem.class, () -> pricing.plans("ADMIN"));
    }
}
