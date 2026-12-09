package kz.interviewplatform.security;

import com.nimbusds.jose.jwk.source.ImmutableSecret;
import java.time.Instant;
import java.util.Base64;
import java.util.List;
import java.util.UUID;
import javax.crypto.SecretKey;
import javax.crypto.spec.SecretKeySpec;
import kz.interviewplatform.repositories.AuthStore;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.security.oauth2.core.OAuth2Error;
import org.springframework.security.oauth2.core.OAuth2TokenValidatorResult;
import org.springframework.security.oauth2.jose.jws.MacAlgorithm;
import org.springframework.security.oauth2.jwt.*;

@Configuration
public class AccessTokens {
    public static final long LIFETIME = 900;
    private static final String ISSUER = "interview-platform";
    private static final String AUDIENCE = "interview-platform-api";

    @Bean
    SecretKey accessTokenKey(AuthSettings settings) {
        byte[] key;
        if (settings.jwtSecret() == null || settings.jwtSecret().isBlank()) {
            if (!settings.localDemo()) throw new IllegalStateException("AUTH_JWT_SECRET is required");
            key = RefreshTokens.randomBytes();
        } else {
            key = Base64.getDecoder().decode(settings.jwtSecret());
        }
        if (key.length < 32) throw new IllegalStateException("AUTH_JWT_SECRET must contain at least 32 bytes");
        return new SecretKeySpec(key, "HmacSHA256");
    }

    @Bean
    JwtEncoder jwtEncoder(SecretKey key) {
        return new NimbusJwtEncoder(new ImmutableSecret<>(key));
    }

    @Bean
    JwtDecoder jwtDecoder(SecretKey key, AuthStore store) {
        var decoder = NimbusJwtDecoder.withSecretKey(key).macAlgorithm(MacAlgorithm.HS256).build();
        var standard = JwtValidators.createDefaultWithIssuer(ISSUER);
        decoder.setJwtValidator(jwt -> {
            var result = standard.validate(jwt);
            if (result.hasErrors()) return result;
            if (jwt.getAudience() != null && jwt.getAudience().contains(AUDIENCE)
                    && jwt.getSubject() != null && jwt.getExpiresAt() != null && Instant.now().isBefore(jwt.getExpiresAt())) {
                try {
                    if (store.activeUser(UUID.fromString(jwt.getSubject())).isPresent()) {
                        return OAuth2TokenValidatorResult.success();
                    }
                } catch (IllegalArgumentException ignored) {
                    // Invalid subject, handled below.
                }
            }
            return OAuth2TokenValidatorResult.failure(new OAuth2Error("invalid_token"));
        });
        return decoder;
    }

    public static String issue(JwtEncoder encoder, UUID userId) {
        var now = Instant.now();
        var claims = JwtClaimsSet.builder().issuer(ISSUER).audience(List.of(AUDIENCE))
                .subject(userId.toString()).issuedAt(now).expiresAt(now.plusSeconds(LIFETIME)).build();
        return encoder.encode(JwtEncoderParameters.from(JwsHeader.with(MacAlgorithm.HS256).build(), claims))
                .getTokenValue();
    }
}
