CREATE TABLE users (
    id uuid PRIMARY KEY,
    email_normalized text NOT NULL UNIQUE,
    password_hash text NOT NULL,
    display_name text,
    ui_locale text NOT NULL DEFAULT 'RU' CHECK (ui_locale IN ('RU', 'KZ', 'EN')),
    preferred_language text CHECK (preferred_language IN ('ENGLISH', 'RUSSIAN', 'KAZAKH', 'KAZAKH_RUSSIAN_MIXED')),
    status text NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE', 'DISABLED', 'DELETION_PENDING')),
    is_admin boolean NOT NULL DEFAULT false,
    email_verified_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    version bigint NOT NULL DEFAULT 0,
    CHECK (email_normalized = lower(btrim(email_normalized)) AND char_length(email_normalized) BETWEEN 1 AND 254)
);

CREATE TABLE auth_refresh_sessions (
    id uuid PRIMARY KEY,
    user_id uuid NOT NULL REFERENCES users (id),
    token_hash text NOT NULL UNIQUE,
    family_id uuid NOT NULL,
    expires_at timestamptz NOT NULL,
    revoked_at timestamptz,
    replaced_by_id uuid,
    created_at timestamptz NOT NULL DEFAULT now(),
    UNIQUE (user_id, family_id, id),
    UNIQUE (replaced_by_id),
    FOREIGN KEY (user_id, family_id, replaced_by_id) REFERENCES auth_refresh_sessions (user_id, family_id, id),
    CHECK (replaced_by_id IS NULL OR (replaced_by_id <> id AND revoked_at IS NOT NULL))
);
CREATE INDEX auth_refresh_sessions_family_idx ON auth_refresh_sessions (family_id);

CREATE TABLE specializations (
    id uuid PRIMARY KEY,
    code text NOT NULL UNIQUE,
    display_name text NOT NULL,
    active boolean NOT NULL DEFAULT true
);

CREATE TABLE technologies (
    id uuid PRIMARY KEY,
    slug text NOT NULL UNIQUE,
    name text NOT NULL,
    category text NOT NULL CHECK (category IN ('LANGUAGE', 'FRAMEWORK', 'RUNTIME', 'DATABASE', 'TOOL', 'CONCEPT', 'OTHER')),
    active boolean NOT NULL DEFAULT true
);

CREATE TABLE specialization_technologies (
    specialization_id uuid NOT NULL REFERENCES specializations (id),
    technology_id uuid NOT NULL REFERENCES technologies (id),
    PRIMARY KEY (specialization_id, technology_id)
);
CREATE INDEX specialization_technologies_technology_idx ON specialization_technologies (technology_id);
