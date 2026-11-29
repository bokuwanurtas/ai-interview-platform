ALTER TABLE interviews ADD COLUMN deleted_at timestamptz;
ALTER TABLE interviews ADD CONSTRAINT interview_deleted_terminal CHECK
    (deleted_at IS NULL OR status IN ('COMPLETED','EXPIRED','CANCELLED'));
CREATE INDEX interviews_purge_idx ON interviews(deleted_at,id) WHERE deleted_at IS NOT NULL;

ALTER TABLE practice_quota_events DROP CONSTRAINT practice_quota_events_interview_id_fkey;
ALTER TABLE practice_quota_events RENAME COLUMN interview_id TO session_key;
ALTER TABLE practice_quota_events ADD COLUMN interview_id uuid REFERENCES interviews(id) ON DELETE SET NULL;
UPDATE practice_quota_events SET interview_id=session_key;
CREATE UNIQUE INDEX practice_quota_event_interview_idx ON practice_quota_events(interview_id) WHERE interview_id IS NOT NULL;
