package kz.interviewplatform.services;

import java.util.UUID;
import kz.interviewplatform.dto.LiveInterviewDtos.Profile;
import lombok.RequiredArgsConstructor;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;

@Service
@RequiredArgsConstructor
public class PracticeProfiles {
    private final JdbcClient jdbc;

    public Profile get(UUID owner) {
        return jdbc.sql("SELECT experience,projects,skills,education FROM practice_profiles WHERE owner_id=?")
                .param(owner).query(Profile.class).optional().orElse(new Profile("", "", "", ""));
    }

    public void save(UUID owner, Profile profile) {
        jdbc.sql("""
                INSERT INTO practice_profiles(owner_id,experience,projects,skills,education)
                VALUES (?,?,?,?,?) ON CONFLICT (owner_id) DO UPDATE SET
                experience=excluded.experience, projects=excluded.projects,
                skills=excluded.skills, education=excluded.education
                """).params(owner, profile.experience(), profile.projects(), profile.skills(), profile.education()).update();
    }

    public void delete(UUID owner) {
        jdbc.sql("DELETE FROM practice_profiles WHERE owner_id=?").param(owner).update();
    }
}
