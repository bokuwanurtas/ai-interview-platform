CREATE TABLE practice_quota_buckets (
    candidate_id uuid NOT NULL REFERENCES users(id),
    window_start timestamptz NOT NULL,
    window_end timestamptz NOT NULL CHECK (window_end > window_start),
    used integer NOT NULL CHECK (used BETWEEN 1 AND 3),
    PRIMARY KEY (candidate_id,window_start)
);

CREATE TABLE practice_quota_events (
    interview_id uuid PRIMARY KEY REFERENCES interviews(id),
    candidate_id uuid NOT NULL,
    window_start timestamptz NOT NULL,
    FOREIGN KEY (candidate_id,window_start) REFERENCES practice_quota_buckets(candidate_id,window_start),
    consumed_at timestamptz NOT NULL
);
