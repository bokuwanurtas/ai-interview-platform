package kz.interviewplatform;

import kz.interviewplatform.config.DemoSettings;
import kz.interviewplatform.config.LiveInterviewSettings;
import kz.interviewplatform.security.AuthSettings;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.boot.security.autoconfigure.UserDetailsServiceAutoConfiguration;

@SpringBootApplication(exclude = UserDetailsServiceAutoConfiguration.class)
@EnableConfigurationProperties({DemoSettings.class, AuthSettings.class, LiveInterviewSettings.class})
public class InterviewPlatformApplication {
    public static void main(String[] args) {
        SpringApplication.run(InterviewPlatformApplication.class, args);
    }
}
