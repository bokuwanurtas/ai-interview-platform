CREATE TABLE company_invitations (
    id uuid PRIMARY KEY,
    company_id uuid NOT NULL,
    vacancy_id uuid NOT NULL,
    template_id uuid NOT NULL,
    token_hash text NOT NULL UNIQUE,
    expires_at timestamptz NOT NULL,
    created_by uuid NOT NULL REFERENCES users(id),
    created_at timestamptz NOT NULL DEFAULT now(),
    revoked_at timestamptz,
    FOREIGN KEY (company_id, vacancy_id, template_id)
        REFERENCES interview_templates(company_id, vacancy_id, id),
    UNIQUE(id, company_id, vacancy_id, template_id)
);
CREATE INDEX company_invitations_company_idx ON company_invitations(company_id,created_at DESC,id DESC);

CREATE TABLE company_interview_sessions (
    id uuid PRIMARY KEY,
    invitation_id uuid NOT NULL UNIQUE,
    company_id uuid NOT NULL,
    vacancy_id uuid NOT NULL,
    template_id uuid NOT NULL,
    candidate_id uuid NOT NULL REFERENCES users(id),
    consent_policy_version text NOT NULL,
    consented_at timestamptz NOT NULL,
    status text NOT NULL DEFAULT 'CREATED'
        CHECK (status IN ('CREATED','IN_PROGRESS','COMPLETED','EXPIRED','CANCELLED')),
    current_ordinal integer NOT NULL DEFAULT 0 CHECK (current_ordinal BETWEEN 0 AND 5),
    started_at timestamptz,
    deadline_at timestamptz,
    finished_at timestamptz,
    reviewed_at timestamptz,
    FOREIGN KEY (invitation_id, company_id, vacancy_id, template_id)
        REFERENCES company_invitations(id, company_id, vacancy_id, template_id),
    UNIQUE(id, template_id),
    CHECK (status NOT IN ('IN_PROGRESS','COMPLETED') OR
        (started_at IS NOT NULL AND deadline_at IS NOT NULL AND deadline_at > started_at AND current_ordinal > 0)),
    CHECK (status IN ('CREATED','IN_PROGRESS') OR finished_at IS NOT NULL)
);
CREATE INDEX company_sessions_tenant_idx ON company_interview_sessions(company_id,finished_at DESC,id DESC);
CREATE INDEX company_sessions_candidate_idx ON company_interview_sessions(candidate_id,consented_at DESC,id DESC);
CREATE INDEX company_sessions_quota_idx ON company_interview_sessions(company_id,started_at);

CREATE TABLE company_interview_answers (
    session_id uuid NOT NULL,
    template_id uuid NOT NULL,
    ordinal integer NOT NULL,
    status text NOT NULL CHECK (status IN ('SUBMITTED','SKIPPED')),
    text text,
    submitted_at timestamptz NOT NULL,
    PRIMARY KEY (session_id, ordinal),
    FOREIGN KEY (session_id, template_id) REFERENCES company_interview_sessions(id,template_id),
    FOREIGN KEY (template_id, ordinal) REFERENCES template_questions(template_id,ordinal),
    CHECK ((status='SUBMITTED' AND text IS NOT NULL AND char_length(text) BETWEEN 1 AND 4000)
        OR (status='SKIPPED' AND text IS NULL))
);

CREATE TABLE company_interview_requests (
    session_id uuid NOT NULL REFERENCES company_interview_sessions(id),
    operation text NOT NULL CHECK (operation IN ('START','ANSWER','SKIP','FINISH','CANCEL')),
    key_hash text NOT NULL,
    request_hash text NOT NULL,
    PRIMARY KEY (session_id,operation,key_hash)
);

CREATE TABLE company_review_notes (
    id uuid PRIMARY KEY,
    session_id uuid NOT NULL REFERENCES company_interview_sessions(id),
    reviewer_id uuid NOT NULL REFERENCES users(id),
    note text NOT NULL CHECK (char_length(note) BETWEEN 1 AND 4000),
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX company_review_notes_session_idx ON company_review_notes(session_id,created_at,id);

CREATE TABLE company_invitation_accept_requests (
    candidate_id uuid NOT NULL REFERENCES users(id),
    key_hash text NOT NULL,
    invitation_id uuid NOT NULL REFERENCES company_invitations(id),
    PRIMARY KEY(candidate_id,key_hash)
);
