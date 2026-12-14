package kz.interviewplatform.auth;

import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

import java.time.Instant;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import java.util.Optional;
import java.util.UUID;

@Repository
class AuthStore {
    record Account(UUID id, String email, String passwordHash, String displayName, String uiLocale,
                   String preferredLanguage, boolean admin, String accountType) {}
    record RefreshSession(UUID id, UUID userId, UUID familyId, OffsetDateTime expiresAt,
                          OffsetDateTime revokedAt, UUID replacedById) {}

    private static final String ACCOUNT_COLUMNS = """
            SELECT id, email_normalized AS email, password_hash, display_name,
                   ui_locale, preferred_language, is_admin AS admin, account_type FROM users
            """;
    private final JdbcClient jdbc;

    AuthStore(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    Optional<Account> activeUser(UUID id) {
        return jdbc.sql(ACCOUNT_COLUMNS + " WHERE id = ? AND status = 'ACTIVE'")
                .param(id).query(Account.class).optional();
    }

    Optional<Account> activeUser(String email) {
        return jdbc.sql(ACCOUNT_COLUMNS + " WHERE email_normalized = ? AND status = 'ACTIVE'")
                .param(email).query(Account.class).optional();
    }

    boolean insertUser(UUID id, String email, String passwordHash, String displayName, String accountType) {
        return jdbc.sql("""
                INSERT INTO users (id, email_normalized, password_hash, display_name, account_type)
                VALUES (?, ?, ?, ?, ?) ON CONFLICT (email_normalized) DO NOTHING
                """).param(id).param(email).param(passwordHash).param(displayName).param(accountType).update() == 1;
    }

    boolean lockActiveUser(UUID id) {
        return jdbc.sql("SELECT id FROM users WHERE id = ? AND status = 'ACTIVE' FOR UPDATE")
                .param(id).query(UUID.class).optional().isPresent();
    }

    void updateProfile(Account account, String displayName, String locale, String language) {
        jdbc.sql("""
                UPDATE users SET display_name = ?, ui_locale = ?, preferred_language = ?,
                    updated_at = now(), version = version + 1 WHERE id = ?
                """).param(displayName).param(locale).param(language).param(account.id()).update();
    }

    Optional<RefreshSession> refreshSession(String hash) {
        return jdbc.sql("""
                SELECT id, user_id, family_id, expires_at, revoked_at, replaced_by_id
                FROM auth_refresh_sessions WHERE token_hash = ?
                """).param(hash).query(RefreshSession.class).optional();
    }

    UUID insertSession(UUID userId, UUID familyId, String hash, Instant expires) {
        UUID id = UUID.randomUUID();
        jdbc.sql("""
                INSERT INTO auth_refresh_sessions (id, user_id, family_id, token_hash, expires_at)
                VALUES (?, ?, ?, ?, ?)
                """).param(id).param(userId).param(familyId).param(hash)
                .param(expires.atOffset(ZoneOffset.UTC)).update();
        return id;
    }

    void replace(UUID oldId, UUID newId) {
        jdbc.sql("UPDATE auth_refresh_sessions SET revoked_at = now(), replaced_by_id = ? WHERE id = ?")
                .param(newId).param(oldId).update();
    }

    void revokeFamily(UUID userId, UUID familyId) {
        jdbc.sql("""
                UPDATE auth_refresh_sessions SET revoked_at = now()
                WHERE user_id = ? AND family_id = ? AND revoked_at IS NULL
                """).param(userId).param(familyId).update();
    }
}
