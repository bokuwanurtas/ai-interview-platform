ALTER TABLE interviews ADD CONSTRAINT interviews_started_deadline_required
    CHECK (status NOT IN ('IN_PROGRESS', 'COMPLETED', 'EXPIRED') OR deadline_at IS NOT NULL);
