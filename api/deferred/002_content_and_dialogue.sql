CREATE TABLE documents (
    document_id text NOT NULL,
    content_version text NOT NULL,
    published boolean NOT NULL DEFAULT false,
    payload jsonb NOT NULL CHECK (jsonb_typeof(payload) = 'object'),
    PRIMARY KEY (document_id, content_version)
);

CREATE UNIQUE INDEX published_document ON documents(document_id) WHERE published;

CREATE TABLE turns (
    user_id uuid NOT NULL REFERENCES profiles(user_id) ON DELETE CASCADE,
    client_turn_id uuid NOT NULL,
    fingerprint bytea NOT NULL,
    response jsonb NOT NULL,
    created_at timestamptz NOT NULL,
    PRIMARY KEY (user_id, client_turn_id)
);
