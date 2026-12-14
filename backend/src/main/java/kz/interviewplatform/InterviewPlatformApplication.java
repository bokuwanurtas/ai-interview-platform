package kz.interviewplatform;

import kz.interviewplatform.auth.AuthSettings;
import kz.interviewplatform.ai.EvaluationSettings;
import kz.interviewplatform.ai.LiveInterviewSettings;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.security.autoconfigure.UserDetailsServiceAutoConfiguration;
import org.springframework.boot.context.properties.EnableConfigurationProperties;

@SpringBootApplication(exclude = UserDetailsServiceAutoConfiguration.class)
@EnableConfigurationProperties({DemoSettings.class, AuthSettings.class, LiveInterviewSettings.class,
        EvaluationSettings.class})
public class InterviewPlatformApplication {
    public static void main(String[] args) {
        SpringApplication.run(InterviewPlatformApplication.class, args);
    }
}
