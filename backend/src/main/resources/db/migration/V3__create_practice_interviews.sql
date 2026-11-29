CREATE TABLE interviews (
    id uuid PRIMARY KEY,
    candidate_id uuid NOT NULL REFERENCES users (id),
    kind text NOT NULL DEFAULT 'PRACTICE' CHECK (kind = 'PRACTICE'),
    mode text NOT NULL CHECK (mode IN ('PRACTICE', 'SIMULATION')),
    status text NOT NULL DEFAULT 'CREATED' CHECK (status IN ('CREATED', 'IN_PROGRESS', 'COMPLETED', 'EXPIRED', 'CANCELLED')),
    specialization_code text NOT NULL REFERENCES specializations (code),
    level text NOT NULL CHECK (level IN ('INTERN', 'JUNIOR', 'MIDDLE', 'SENIOR')),
    type text NOT NULL DEFAULT 'TECHNICAL' CHECK (type = 'TECHNICAL'),
    language text NOT NULL CHECK (language IN ('ENGLISH', 'RUSSIAN', 'KAZAKH', 'KAZAKH_RUSSIAN_MIXED')),
    report_language text NOT NULL CHECK (report_language IN ('ENGLISH', 'RUSSIAN', 'KAZAKH', 'KAZAKH_RUSSIAN_MIXED')),
    configuration_snapshot jsonb NOT NULL,
    target_questions integer NOT NULL CHECK (target_questions BETWEEN 1 AND 5),
    duration_seconds integer NOT NULL CHECK (duration_seconds IN (600, 900)),
    started_at timestamptz,
    deadline_at timestamptz,
    finished_at timestamptz,
    current_ordinal integer NOT NULL DEFAULT 0 CHECK (current_ordinal BETWEEN 0 AND target_questions),
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    version bigint NOT NULL DEFAULT 0,
    UNIQUE (id, candidate_id),
    CHECK (
        (status = 'CREATED' AND started_at IS NULL AND deadline_at IS NULL AND finished_at IS NULL AND current_ordinal = 0)
        OR (status = 'IN_PROGRESS' AND started_at IS NOT NULL AND deadline_at > started_at
            AND finished_at IS NULL AND current_ordinal > 0)
        OR (status IN ('COMPLETED', 'EXPIRED') AND started_at IS NOT NULL AND deadline_at > started_at
            AND finished_at IS NOT NULL AND current_ordinal > 0)
        OR (status = 'CANCELLED' AND finished_at IS NOT NULL)
    )
);
CREATE INDEX interviews_candidate_created_idx ON interviews (candidate_id, created_at DESC, id DESC);

CREATE TABLE interview_technologies (
    interview_id uuid NOT NULL REFERENCES interviews (id),
    technology_id uuid REFERENCES technologies (id),
    label_snapshot text NOT NULL CHECK (char_length(label_snapshot) BETWEEN 1 AND 60),
    normalized_label text NOT NULL,
    ordinal integer NOT NULL CHECK (ordinal BETWEEN 1 AND 5),
    PRIMARY KEY (interview_id, normalized_label),
    UNIQUE (interview_id, ordinal)
);

CREATE TABLE interview_questions (
    id uuid PRIMARY KEY,
    interview_id uuid NOT NULL REFERENCES interviews (id),
    ordinal integer NOT NULL CHECK (ordinal BETWEEN 1 AND 5),
    prompt_text text NOT NULL,
    technology_label text NOT NULL,
    topic_label text NOT NULL,
    difficulty text NOT NULL CHECK (difficulty IN ('EASY', 'MEDIUM', 'HARD')),
    source text NOT NULL CHECK (source = 'MOCK'),
    prompt_version text NOT NULL,
    UNIQUE (interview_id, ordinal),
    UNIQUE (interview_id, id)
);

CREATE TABLE answers (
    id uuid PRIMARY KEY,
    interview_id uuid NOT NULL,
    question_id uuid NOT NULL UNIQUE,
    candidate_id uuid NOT NULL,
    status text NOT NULL DEFAULT 'SUBMITTED' CHECK (status IN ('SUBMITTED', 'SKIPPED')),
    text text,
    submitted_at timestamptz NOT NULL,
    FOREIGN KEY (interview_id, candidate_id) REFERENCES interviews (id, candidate_id),
    FOREIGN KEY (interview_id, question_id) REFERENCES interview_questions (interview_id, id),
    UNIQUE (interview_id, id),
    CHECK ((status = 'SUBMITTED' AND text IS NOT NULL AND char_length(text) BETWEEN 1 AND 4000
            AND text ~ '[^[:space:]]') OR (status = 'SKIPPED' AND text IS NULL))
);

CREATE TABLE idempotency_records (
    actor_id uuid NOT NULL,
    interview_id uuid NOT NULL,
    route_key text NOT NULL CHECK (route_key IN ('START', 'ANSWER')),
    key_hash text NOT NULL,
    request_hash text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    expires_at timestamptz NOT NULL,
    FOREIGN KEY (interview_id, actor_id) REFERENCES interviews (id, candidate_id),
    PRIMARY KEY (actor_id, interview_id, route_key, key_hash)
);
