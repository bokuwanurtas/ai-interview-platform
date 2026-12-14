-- Simple company accounts: a checkbox at registration marks the account as a company.
ALTER TABLE users ADD COLUMN account_type text NOT NULL DEFAULT 'CANDIDATE'
    CHECK (account_type IN ('CANDIDATE', 'COMPANY'));

-- A link a company sends to candidates. The company sets all interview parameters.
CREATE TABLE interview_links (
    id uuid PRIMARY KEY,
    company_user_id uuid NOT NULL REFERENCES users (id),
    token text NOT NULL UNIQUE CHECK (char_length(token) BETWEEN 20 AND 64),
    title text NOT NULL CHECK (char_length(title) BETWEEN 1 AND 160),
    industry text NOT NULL CHECK (char_length(industry) BETWEEN 1 AND 120),
    profession text NOT NULL CHECK (char_length(profession) BETWEEN 1 AND 120),
    job_description text CHECK (char_length(job_description) <= 8000),
    language text NOT NULL CHECK (language IN ('ENGLISH', 'RUSSIAN', 'KAZAKH', 'KAZAKH_RUSSIAN_MIXED')),
    level text NOT NULL CHECK (level IN ('INTERN', 'JUNIOR', 'MIDDLE', 'SENIOR')),
    duration_minutes integer NOT NULL CHECK (duration_minutes BETWEEN 10 AND 30),
    active boolean NOT NULL DEFAULT true,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX interview_links_company_idx ON interview_links (company_user_id, created_at DESC);

-- One account = one attempt per link (UNIQUE). An attempt stays IN_PROGRESS across
-- disconnects/crashes and is resumed; only an explicit finish or the time limit completes it.
CREATE TABLE interview_link_attempts (
    id uuid PRIMARY KEY,
    link_id uuid NOT NULL REFERENCES interview_links (id),
    candidate_id uuid NOT NULL REFERENCES users (id),
    status text NOT NULL DEFAULT 'IN_PROGRESS' CHECK (status IN ('IN_PROGRESS', 'COMPLETED')),
    transcript jsonb NOT NULL DEFAULT '[]'::jsonb,
    elapsed_seconds integer NOT NULL DEFAULT 0 CHECK (elapsed_seconds >= 0),
    started_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    finished_at timestamptz,
    evaluation_status text NOT NULL DEFAULT 'PENDING' CHECK (evaluation_status IN ('PENDING', 'READY', 'FAILED')),
    evaluation_attempted_at timestamptz,
    score integer CHECK (score BETWEEN 0 AND 100),
    evaluation jsonb,
    UNIQUE (link_id, candidate_id),
    CHECK (status = 'IN_PROGRESS' OR finished_at IS NOT NULL)
);
CREATE INDEX interview_link_attempts_rank_idx ON interview_link_attempts (link_id, score DESC NULLS LAST);
