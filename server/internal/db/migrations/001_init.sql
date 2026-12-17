-- Eterna Saga schema, GDD section 13 (accounts, characters, character_skills, items) plus login sessions.

CREATE TABLE accounts (
    id            BIGSERIAL PRIMARY KEY,
    username      TEXT        NOT NULL UNIQUE,
    password_hash TEXT        NOT NULL,
    email         TEXT,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    banned_until  TIMESTAMPTZ,
    last_server   TEXT        NOT NULL DEFAULT 'embun'
);

-- A login token is only stored hashed; the client keeps the plain value.
CREATE TABLE sessions (
    token_hash BYTEA       PRIMARY KEY,
    account_id BIGINT      NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    expires_at TIMESTAMPTZ NOT NULL
);
CREATE INDEX sessions_account_idx ON sessions(account_id);

CREATE TABLE characters (
    id             BIGSERIAL PRIMARY KEY,
    account_id     BIGINT      NOT NULL REFERENCES accounts(id) ON DELETE CASCADE,
    server_id      TEXT        NOT NULL,
    slot           SMALLINT    NOT NULL CHECK (slot >= 0 AND slot < 5),
    name           TEXT        NOT NULL,
    gender         TEXT        NOT NULL,
    hair_style     TEXT        NOT NULL,
    hair_color     TEXT        NOT NULL,
    job            TEXT        NOT NULL DEFAULT 'fledgling',
    base_level     INT         NOT NULL DEFAULT 1,
    job_level      INT         NOT NULL DEFAULT 1,
    base_exp       BIGINT      NOT NULL DEFAULT 0,
    job_exp        BIGINT      NOT NULL DEFAULT 0,
    str            INT         NOT NULL DEFAULT 1,
    agi            INT         NOT NULL DEFAULT 1,
    vit            INT         NOT NULL DEFAULT 1,
    "int"          INT         NOT NULL DEFAULT 1,
    dex            INT         NOT NULL DEFAULT 1,
    luk            INT         NOT NULL DEFAULT 1,
    stat_points    INT         NOT NULL DEFAULT 0,
    skill_points   INT         NOT NULL DEFAULT 0,
    zel            BIGINT      NOT NULL DEFAULT 0,
    hp             INT         NOT NULL DEFAULT 120,
    sp             INT         NOT NULL DEFAULT 24,
    hp_max         INT         NOT NULL DEFAULT 120,
    sp_max         INT         NOT NULL DEFAULT 24,
    map            TEXT        NOT NULL DEFAULT 'valcrest',
    x              INT         NOT NULL DEFAULT 0,
    y              INT         NOT NULL DEFAULT 0,
    save_map       TEXT        NOT NULL DEFAULT 'valcrest',
    save_x         INT         NOT NULL DEFAULT 0,
    save_y         INT         NOT NULL DEFAULT 0,
    -- false until the client sends its first progress; a new character starts from the client's defaults.
    progress_saved BOOLEAN     NOT NULL DEFAULT false,
    -- what the tables do not model yet (quests, hotbar, visited maps ...), JSON text from the client.
    extra          JSONB       NOT NULL DEFAULT '{}',
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    last_played    TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (account_id, server_id, slot)
);
-- Names are unique per server and case-insensitive, across every account.
CREATE UNIQUE INDEX characters_name_idx ON characters(server_id, lower(name));

CREATE TABLE character_skills (
    character_id BIGINT   NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
    skill_id     TEXT     NOT NULL,
    level        SMALLINT NOT NULL CHECK (level >= 0),
    PRIMARY KEY (character_id, skill_id)
);

-- One row per stack. owner_id points at a character, storage, cart or guild by owner_type, so no foreign key.
CREATE TABLE items (
    id            BIGSERIAL PRIMARY KEY,
    owner_type    TEXT     NOT NULL CHECK (owner_type IN ('char', 'storage', 'cart', 'guild')),
    owner_id      BIGINT   NOT NULL,
    item_def_id   TEXT     NOT NULL,
    amount        INT      NOT NULL CHECK (amount > 0),
    refine        SMALLINT NOT NULL DEFAULT 0,
    card1         TEXT,
    card2         TEXT,
    card3         TEXT,
    card4         TEXT,
    equipped_slot TEXT,
    crafted_by    BIGINT
);
CREATE INDEX items_owner_idx ON items(owner_type, owner_id);
