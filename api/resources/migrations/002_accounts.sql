CREATE TABLE accounts (
        firebase_uid TEXT PRIMARY KEY CHECK (char_length(firebase_uid) BETWEEN 1 AND 128),
        display_name TEXT NOT NULL DEFAULT '' CHECK (char_length(display_name) <= 100),
        created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
        updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
