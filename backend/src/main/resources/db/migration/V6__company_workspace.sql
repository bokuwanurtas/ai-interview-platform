CREATE TABLE companies (
    id uuid PRIMARY KEY,
    name text NOT NULL CHECK (char_length(name) BETWEEN 1 AND 120),
    description text CHECK (char_length(description) <= 2000),
    website text,
    created_by uuid NOT NULL REFERENCES users(id),
    status text NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE', 'SUSPENDED')),
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX companies_created_by_idx ON companies(created_by);

CREATE TABLE company_members (
    company_id uuid NOT NULL REFERENCES companies(id),
    user_id uuid NOT NULL REFERENCES users(id),
    role text NOT NULL CHECK (role IN ('OWNER','RECRUITER','REVIEWER')),
    status text NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE','REMOVED')),
    created_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (company_id,user_id)
);
CREATE INDEX company_members_user_idx ON company_members(user_id,status);

CREATE TABLE vacancies (
    id uuid PRIMARY KEY,
    company_id uuid NOT NULL REFERENCES companies(id),
    title text NOT NULL CHECK (char_length(title) BETWEEN 1 AND 160),
    description text NOT NULL CHECK (char_length(description) BETWEEN 1 AND 10000),
    level text NOT NULL CHECK (level IN ('INTERN','JUNIOR','MIDDLE','SENIOR')),
    technologies_snapshot jsonb NOT NULL,
    status text NOT NULL DEFAULT 'DRAFT' CHECK (status IN ('DRAFT','OPEN','CLOSED')),
    version bigint NOT NULL DEFAULT 0,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE(company_id,id)
);
CREATE INDEX vacancies_company_created_idx ON vacancies(company_id,created_at DESC,id DESC);

CREATE TABLE interview_templates (
    id uuid PRIMARY KEY,
    company_id uuid NOT NULL,
    vacancy_id uuid NOT NULL,
    logical_key uuid NOT NULL,
    revision integer NOT NULL CHECK (revision > 0),
    status text NOT NULL DEFAULT 'DRAFT' CHECK (status IN ('DRAFT','PUBLISHED','ARCHIVED')),
    language text NOT NULL CHECK (language IN ('ENGLISH','RUSSIAN','KAZAKH','KAZAKH_RUSSIAN_MIXED')),
    duration_seconds integer NOT NULL CHECK (duration_seconds BETWEEN 600 AND 3600),
    policy_version text NOT NULL,
    version bigint NOT NULL DEFAULT 0,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    FOREIGN KEY(company_id,vacancy_id) REFERENCES vacancies(company_id,id),
    UNIQUE(company_id, vacancy_id, id),
    UNIQUE(company_id,logical_key,revision)
);
CREATE INDEX templates_vacancy_idx ON interview_templates(company_id,vacancy_id);

CREATE TABLE template_questions (
    template_id uuid NOT NULL REFERENCES interview_templates(id),
    ordinal integer NOT NULL CHECK (ordinal BETWEEN 1 AND 5),
    text text NOT NULL CHECK (char_length(text) BETWEEN 1 AND 4000),
    topic_label text NOT NULL CHECK (char_length(topic_label) BETWEEN 1 AND 80),
    reviewer_reference text CHECK (char_length(reviewer_reference) <= 4000),
    PRIMARY KEY (template_id,ordinal)
);
