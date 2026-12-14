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

import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** With API_DOCS_ENABLED=true only the documentation GET routes open up. */
@WebMvcTest(controllers = SecurityApiDocsEnabledTest.Probe.class, properties = "springdoc.api-docs.enabled=true",
        excludeAutoConfiguration = UserDetailsServiceAutoConfiguration.class)
@Import(SecurityConfiguration.class)
class SecurityApiDocsEnabledTest {
    @RestController
    static class Probe {}

    @MockitoBean
    private JwtDecoder decoder;

    @Autowired
    private MockMvc mvc;

    @Test
    void docsAreReachableButNothingElseOpens() throws Exception {
        // The slice has no springdoc controller, so an open route answers 404 instead of 403.
        for (String route : new String[]{"/v3/api-docs", "/swagger-ui.html", "/swagger-ui/index.html"}) {
            assertNotEquals(403, mvc.perform(get(route)).andReturn().getResponse().getStatus(), route);
        }
        mvc.perform(post("/v3/api-docs")).andExpect(status().isForbidden());
        mvc.perform(get("/actuator/env")).andExpect(status().isForbidden());
        mvc.perform(get("/api/v1/me").servletPath("/api/v1/me")).andExpect(status().isUnauthorized());
    }
}
