package kz.interviewplatform.config;

import java.time.Clock;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration
class PracticeClockConfiguration {
    @Bean
    Clock interviewClock() { return Clock.systemUTC(); }
}
