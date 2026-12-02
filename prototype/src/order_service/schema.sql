-- S-06 Order Service — prototype schema (PostgreSQL 16).
-- Every statement is idempotent so the migration can run on every deployment.

CREATE TABLE IF NOT EXISTS orders (
    order_id             uuid PRIMARY KEY,
    consumer_id          text        NOT NULL,
    store_id             text        NOT NULL,
    status               text        NOT NULL CHECK (status IN (
                             'CREATED', 'PAYMENT_AUTHORIZED', 'SENT_TO_MERCHANT', 'CONFIRMED',
                             'PREPARING', 'READY', 'PICKED_UP', 'DELIVERED', 'CANCELLED', 'FAILED')),
    currency             text        NOT NULL DEFAULT 'USD',
    subtotal_cents       integer     NOT NULL CHECK (subtotal_cents >= 0),
    fees_cents           integer     NOT NULL CHECK (fees_cents >= 0),
    tax_cents            integer     NOT NULL CHECK (tax_cents >= 0),
    total_cents          integer     NOT NULL CHECK (total_cents >= 0),
    payment_intent_id    text        NOT NULL,
    delivery_address     jsonb       NOT NULL,
    window_start         timestamptz NOT NULL,
    window_end           timestamptz NOT NULL,
    cancel_reason        text,
    version              integer     NOT NULL DEFAULT 1,
    created_at           timestamptz NOT NULL DEFAULT now(),
    updated_at           timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS orders_consumer_idx ON orders (consumer_id, created_at DESC);

CREATE TABLE IF NOT EXISTS order_items (
    order_id         uuid    NOT NULL REFERENCES orders (order_id),
    line_no          integer NOT NULL,
    item_id          text    NOT NULL,
    name             text    NOT NULL,
    quantity         integer NOT NULL CHECK (quantity BETWEEN 1 AND 50),
    unit_price_cents integer NOT NULL CHECK (unit_price_cents >= 0),
    PRIMARY KEY (order_id, line_no)
);

CREATE TABLE IF NOT EXISTS order_state_history (
    id          bigserial   PRIMARY KEY,
    order_id    uuid        NOT NULL REFERENCES orders (order_id),
    from_status text,
    to_status   text        NOT NULL,
    reason      text,
    event_id    uuid,
    at          timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS history_order_idx ON order_state_history (order_id, id);

-- Idempotency (NFR-13, ADR-03): one row per client Idempotency-Key, written in the
-- same transaction as the order, so a retried checkout can never create two orders.
CREATE TABLE IF NOT EXISTS idempotency_keys (
    idem_key      text        PRIMARY KEY,
    request_hash  text        NOT NULL,
    order_id      uuid        NOT NULL,
    response_code integer     NOT NULL,
    response_body jsonb       NOT NULL,
    created_at    timestamptz NOT NULL DEFAULT now()
);

-- Transactional outbox (ADR-05).
CREATE TABLE IF NOT EXISTS outbox (
    id           bigserial   PRIMARY KEY,
    event_id     uuid        NOT NULL UNIQUE,
    aggregate_id uuid        NOT NULL,
    event_type   text        NOT NULL,
    payload      jsonb       NOT NULL,
    created_at   timestamptz NOT NULL DEFAULT now(),
    published_at timestamptz
);
CREATE INDEX IF NOT EXISTS outbox_unpublished_idx ON outbox (id) WHERE published_at IS NULL;

-- Idempotent consumer (ADR-02): events already applied by the S-06 event consumer.
CREATE TABLE IF NOT EXISTS processed_events (
    event_id     uuid        PRIMARY KEY,
    event_type   text        NOT NULL,
    processed_at timestamptz NOT NULL DEFAULT now()
);
