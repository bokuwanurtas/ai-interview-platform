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
        // API docs are closed unless API_DOCS_ENABLED is set.
        mvc.perform(get("/v3/api-docs")).andExpect(status().isForbidden());
        mvc.perform(get("/swagger-ui.html")).andExpect(status().isForbidden());
    }

    @Test
    void profileRequiresBearerAndCookieMutationRequiresCsrf() throws Exception {
        mvc.perform(get("/api/v1/me").servletPath("/api/v1/me")).andExpect(status().isUnauthorized());
        mvc.perform(post("/api/v1/live/turn").servletPath("/api/v1/live/turn"))
                .andExpect(status().isUnauthorized());
        for (String route : new String[]{"/api/v1/live/suggestion", "/api/v1/resumes/parse"}) {
            mvc.perform(post(route).servletPath(route)).andExpect(status().isUnauthorized());
        }
        mvc.perform(get("/api/v1/me/resume").servletPath("/api/v1/me/resume"))
                .andExpect(status().isUnauthorized());
        mvc.perform(post("/api/v1/auth/refresh").servletPath("/api/v1/auth/refresh"))
                .andExpect(status().isForbidden());
    }
}
