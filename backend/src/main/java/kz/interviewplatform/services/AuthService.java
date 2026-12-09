package kz.interviewplatform.services;

import java.time.Duration;
import java.time.Instant;
import java.util.Optional;
import java.util.UUID;
import kz.interviewplatform.ApiProblem;
import kz.interviewplatform.dto.AuthSessionDtos.ProfileUpdate;
import kz.interviewplatform.dto.AuthSessionDtos.Session;
import kz.interviewplatform.dto.AuthSessionDtos.User;
import kz.interviewplatform.models.AuthModels;
import kz.interviewplatform.repositories.AuthStore;
import kz.interviewplatform.security.AccessTokens;
import kz.interviewplatform.security.RefreshTokens;
import org.springframework.http.HttpStatus;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.security.oauth2.jwt.JwtEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class AuthService {
    private static final Duration FAMILY_LIFETIME = Duration.ofDays(7);

    private final AuthStore store;
    private final PasswordEncoder passwords;
    private final JwtEncoder encoder;
    private final String dummyHash;

    AuthService(AuthStore store, PasswordEncoder passwords, JwtEncoder encoder) {
        this.store = store;
        this.passwords = passwords;
        this.encoder = encoder;
        this.dummyHash = passwords.encode(RefreshTokens.create());
    }

    public User register(String email, String password, String displayName) {
        UUID id = UUID.randomUUID();
        if (!store.insertUser(id, email, passwords.encode(password), displayName)) {
            throw new ApiProblem(HttpStatus.CONFLICT, "REGISTRATION_UNAVAILABLE", "Registration unavailable.");
        }
        return user(store.activeUser(id).orElseThrow());
    }

    @Transactional
    public Session login(String email, String password) {
        var account = store.activeUser(email);
        boolean matches = passwords.matches(password, account.map(AuthModels.Account::passwordHash).orElse(dummyHash));
        if (!matches || account.isEmpty() || !store.lockActiveUser(account.get().id())) {
            throw new ApiProblem(HttpStatus.UNAUTHORIZED, "INVALID_CREDENTIALS", "Invalid credentials.");
        }
        return createSession(account.get(), UUID.randomUUID(), Instant.now().plus(FAMILY_LIFETIME), null);
    }

    @Transactional
    public Optional<Session> refresh(String raw) {
        var session = lockedSession(raw);
        if (session.isEmpty()) return Optional.empty();
        var old = session.get();
        if (!Instant.now().isBefore(old.expiresAt().toInstant())) return Optional.empty();
        if (old.revokedAt() != null) {
            if (old.replacedById() != null) store.revokeFamily(old.userId(), old.familyId());
            return Optional.empty();
        }
        var account = store.activeUser(old.userId()).orElseThrow();
        return Optional.of(createSession(account, old.familyId(), old.expiresAt().toInstant(), old.id()));
    }

    @Transactional
    public void logout(String raw) {
        lockedSession(raw).ifPresent(session -> store.revokeFamily(session.userId(), session.familyId()));
    }

    public User profile(UUID id) {
        return user(store.activeUser(id).orElseThrow(AuthService::unauthorized));
    }

    @Transactional
    public User updateProfile(UUID id, ProfileUpdate patch) {
        if (!store.lockActiveUser(id)) throw unauthorized();
        var account = store.activeUser(id).orElseThrow();
        store.updateProfile(account, patch.displayNameSet() ? patch.displayName() : account.displayName(),
                patch.uiLocale() == null ? account.uiLocale() : patch.uiLocale(),
                patch.languageSet() ? patch.preferredLanguage() : account.preferredLanguage());
        return profile(id);
    }

    private Optional<AuthModels.RefreshSession> lockedSession(String raw) {
        if (!RefreshTokens.valid(raw)) return Optional.empty();
        String hash = RefreshTokens.hash(raw);
        var found = store.refreshSession(hash);
        if (found.isEmpty() || !store.lockActiveUser(found.get().userId())) return Optional.empty();
        // A rotation or logout may have committed while this transaction waited for the user lock.
        return store.refreshSession(hash);
    }

    private Session createSession(AuthModels.Account account, UUID familyId, Instant expires, UUID replaces) {
        String refreshToken = RefreshTokens.create();
        UUID id = store.insertSession(account.id(), familyId, RefreshTokens.hash(refreshToken), expires);
        if (replaces != null) store.replace(replaces, id);
        return new Session(user(account), AccessTokens.issue(encoder, account.id()), refreshToken, expires);
    }

    private static User user(AuthModels.Account account) {
        return new User(account.id(), account.email(), account.displayName(), account.uiLocale(),
                account.preferredLanguage(), account.admin());
    }

    public static ApiProblem unauthorized() {
        return new ApiProblem(HttpStatus.UNAUTHORIZED, "UNAUTHORIZED", "Authentication required.");
    }
}
