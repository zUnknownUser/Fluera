CREATE TABLE profiles (
    user_id uuid PRIMARY KEY,
    installation_id uuid NOT NULL,
    token_hash bytea NOT NULL UNIQUE CHECK (octet_length(token_hash) = 32),
    created_at timestamptz NOT NULL,
    expires_at timestamptz NOT NULL,
    revision bigint NOT NULL DEFAULT 0 CHECK (revision >= 0),
    progress jsonb NOT NULL CHECK (jsonb_typeof(progress) = 'object')
);

CREATE TABLE attempts (
    user_id uuid NOT NULL REFERENCES profiles(user_id) ON DELETE CASCADE,
    event_id uuid NOT NULL,
    revision bigint NOT NULL CHECK (revision > 0),
    event jsonb NOT NULL CHECK (jsonb_typeof(event) = 'object'),
    outcome text NOT NULL CHECK (outcome IN ('correct', 'incorrect', 'unassessed')),
    received_at timestamptz NOT NULL,
    PRIMARY KEY (user_id, event_id),
    UNIQUE (user_id, revision)
);
