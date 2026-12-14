CREATE TABLE practice_profiles (
    owner_id uuid PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    experience varchar(600) NOT NULL,
    projects varchar(600) NOT NULL,
    skills varchar(600) NOT NULL,
    education varchar(600) NOT NULL
);
