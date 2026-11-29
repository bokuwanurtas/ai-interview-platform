package kz.interviewplatform.auth;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.util.Base64;
import java.util.HexFormat;

final class RefreshTokens {
    private static final SecureRandom RANDOM = new SecureRandom();

    static byte[] randomBytes() {
        byte[] bytes = new byte[32];
        RANDOM.nextBytes(bytes);
        return bytes;
    }

    static String create() {
        return Base64.getUrlEncoder().withoutPadding().encodeToString(randomBytes());
    }

    static boolean valid(String value) {
        return value != null && value.length() == 43 && value.matches("[A-Za-z0-9_-]+");
    }

    static String hash(String value) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256")
                    .digest(value.getBytes(StandardCharsets.US_ASCII)));
        } catch (NoSuchAlgorithmException ex) {
            throw new IllegalStateException(ex);
        }
    }

    private RefreshTokens() {}
}
