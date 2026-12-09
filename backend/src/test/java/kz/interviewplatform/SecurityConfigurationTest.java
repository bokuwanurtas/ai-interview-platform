package kz.interviewplatform;

import kz.interviewplatform.security.SecurityConfiguration;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.security.autoconfigure.UserDetailsServiceAutoConfiguration;
import org.springframework.boot.webmvc.test.autoconfigure.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.security.oauth2.jwt.JwtDecoder;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.web.bind.annotation.RestController;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@WebMvcTest(controllers = SecurityConfigurationTest.Probe.class,
        excludeAutoConfiguration = UserDetailsServiceAutoConfiguration.class)
@Import(SecurityConfiguration.class)
class SecurityConfigurationTest {
    @RestController
    static class Probe {}

    @MockitoBean
    private JwtDecoder decoder;

    @Autowired
    private MockMvc mvc;

    @Test
    void deniesUnimplementedApiAndOtherActuatorEndpoints() throws Exception {
        mvc.perform(get("/api/v1/practice/interviews")).andExpect(status().isForbidden());
        mvc.perform(get("/actuator/env")).andExpect(status().isForbidden());
        mvc.perform(get("/actuator/health/db")).andExpect(status().isForbidden());
    }

    @Test
    void profileRequiresBearerAndCookieMutationRequiresCsrf() throws Exception {
        mvc.perform(get("/api/v1/me").servletPath("/api/v1/me")).andExpect(status().isUnauthorized());
        mvc.perform(post("/api/v1/live/token").servletPath("/api/v1/live/token"))
                .andExpect(status().isUnauthorized());
        mvc.perform(post("/api/v1/auth/refresh").servletPath("/api/v1/auth/refresh"))
                .andExpect(status().isForbidden());
    }
}
