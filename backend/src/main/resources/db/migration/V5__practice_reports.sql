ALTER TABLE idempotency_records DROP CONSTRAINT idempotency_records_route_key_check;
ALTER TABLE idempotency_records ADD CONSTRAINT idempotency_records_route_key_check
    CHECK (route_key IN ('START', 'ANSWER', 'SKIP', 'FINISH', 'CANCEL'));

ALTER TABLE interviews ADD COLUMN finish_reason text
    CHECK (finish_reason IN ('ALL_QUESTIONS', 'EARLY_FINISH', 'DEADLINE', 'CANCELLED'));
UPDATE interviews SET finish_reason = CASE status
    WHEN 'COMPLETED' THEN 'ALL_QUESTIONS' WHEN 'EXPIRED' THEN 'DEADLINE' ELSE 'CANCELLED' END
WHERE status IN ('COMPLETED', 'EXPIRED', 'CANCELLED');

CREATE TABLE practice_reports (
    interview_id uuid PRIMARY KEY REFERENCES interviews (id),
    snapshot jsonb NOT NULL,
    generated_at timestamptz NOT NULL DEFAULT now()
);
