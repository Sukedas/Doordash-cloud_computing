"""S-06 Order Service — Lambda entry points of the Delivery 4 vertical slice.

    api_handler      API Gateway (HTTP API, payload v2) -> POST /v1/orders, GET /v1/orders/{id}, GET /health
    events_handler   SQS inbox (merchant.events from S-08) -> order state machine
    relay_handler    EventBridge every minute -> transactional-outbox relay (ADR-05)
    admin_handler    manual invoke -> migrate | stats | verify (used by setup.sh and the chaos scripts)

Placing an order follows Delivery 2 (ADR-03, ADR-05, NFR-13):
  validate cart (C3 stub) -> quote window (C4 stub) -> DB ping -> authorize (C5 stub, idempotent)
  -> ONE transaction {idempotency key, order, items, state history, outbox row}
  -> best-effort publish of the outbox row to SQS (the relay retries anything left behind).
"""
from __future__ import annotations

import base64
import json
import os
import random
import re
import time
from pathlib import Path

import boto3
from botocore.config import Config
from pg8000.exceptions import DatabaseError

import db
import domain
from observability import log, metric, to_jsonable

UUID_RE = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")
RETRY_AFTER_SECONDS = os.environ.get("RETRY_AFTER_SECONDS", "5")

_sqs = None


def _sqs_client():
    global _sqs
    if _sqs is None:
        _sqs = boto3.client("sqs", config=Config(connect_timeout=2, read_timeout=3,
                                                  retries={"max_attempts": 2, "mode": "standard"}))
    return _sqs


# ---------------------------------------------------------------------------------- helpers
def _response(status: int, body: dict, headers: dict | None = None, request_id: str = "") -> dict:
    return {
        "statusCode": status,
        "headers": {"content-type": "application/json", "x-request-id": request_id, **(headers or {})},
        "body": json.dumps(to_jsonable(body)),
    }


def _error(status: int, code: str, message: str, request_id: str, retryable: bool = False, **extra) -> dict:
    headers = {"retry-after": RETRY_AFTER_SECONDS} if retryable else {}
    return _response(status, {"error": {"code": code, "message": message, "retryable": retryable, **extra}},
                     headers, request_id)


def _unavailable(request_id: str) -> dict:
    metric("DbUnavailable")
    return _error(503, "ORDER_STORE_UNAVAILABLE",
                  "No order was created. Retry with the same Idempotency-Key; a payment authorization "
                  "is reused, never duplicated.", request_id, retryable=True)


def _chaos(context) -> None:
    """Fault injection for resilience Scenario A (controlled by Lambda environment variables)."""
    mode = os.environ.get("CHAOS_MODE", "none")
    rate = float(os.environ.get("CHAOS_RATE", "0") or 0)
    if mode == "none" or random.random() >= rate:
        return
    log("WARN", "chaos_injected", mode=mode)
    if mode == "hang":                      # unresponsive instance: run into the Lambda timeout
        remaining = context.get_remaining_time_in_millis() / 1000 if context else 1
        time.sleep(remaining + 1)
    if mode == "crash_after_commit":
        raise RuntimeError("chaos: execution environment crashed after commit")


# Only OrderCreated has a consumer on the merchant queue (S-08). Every other order event goes to the
# order-events queue, which stands in for the order.events topic of Delivery 3 (notifications, payment
# void, analytics). Without this routing the Floci run showed half of the merchant-queue traffic being
# events that S-08 acknowledges and ignores (Delivery 4, finding F9).
MERCHANT_EVENT_TYPES = {"OrderCreated"}


def _destination(event_type: str) -> str:
    if event_type in MERCHANT_EVENT_TYPES:
        return os.environ["MERCHANT_QUEUE_URL"]
    return os.environ.get("ORDER_EVENTS_QUEUE_URL") or os.environ["MERCHANT_QUEUE_URL"]


def publish(events: list[dict]) -> list[str]:
    """Send events to their queue; mark them published. Returns published event ids."""
    if not events:
        return []
    by_queue: dict[str, list[dict]] = {}
    for ev in events:
        by_queue.setdefault(_destination(ev["event_type"]), []).append(ev)
    sent: list[str] = []
    for queue_url, queued in by_queue.items():
        for i in range(0, len(queued), 10):
            chunk = queued[i:i + 10]
            try:
                resp = _sqs_client().send_message_batch(QueueUrl=queue_url, Entries=[{
                    "Id": str(n),
                    "MessageBody": json.dumps(ev),
                    "MessageAttributes": {"event_type": {"DataType": "String", "StringValue": ev["event_type"]}},
                } for n, ev in enumerate(chunk)])
            except Exception as exc:  # noqa: BLE001 - the relay will retry
                log("WARN", "publish_failed", error=str(exc), count=len(chunk))
                continue
            sent += [chunk[int(s["Id"])]["event_id"] for s in resp.get("Successful", [])]
    if sent:
        try:
            with db.transaction() as con:
                con.run("UPDATE outbox SET published_at = now() WHERE event_id::text = ANY(:ids) "
                        "AND published_at IS NULL", ids=sent)
        except Exception as exc:  # noqa: BLE001 - duplicates are absorbed by idempotent consumers
            log("WARN", "mark_published_failed", error=str(exc), count=len(sent))
    return sent


def _lookup_idempotency(key: str):
    rows = db.query("SELECT request_hash, order_id, response_code, response_body FROM idempotency_keys "
                    "WHERE idem_key = :k", k=key)
    return rows[0] if rows else None


def _replay(record: dict, req_hash: str, request_id: str) -> dict:
    if record["request_hash"] != req_hash:
        return _error(409, "IDEMPOTENCY_KEY_REUSED",
                      "This Idempotency-Key was already used with a different request body.", request_id)
    metric("OrderReplays")
    return _response(record["response_code"], record["response_body"], {"idempotent-replay": "true"}, request_id)


# ------------------------------------------------------------------------------- checkout
def place_order(key: str, body: dict, request_id: str, context=None) -> dict:
    started = time.perf_counter()
    req_hash = domain.request_hash(body)

    existing = _lookup_idempotency(key)                      # fast path, no side effects
    if existing:
        return _replay(existing, req_hash, request_id)

    cart = domain.validate_cart(body)
    totals = domain.price(cart["items"])
    window_start, window_end = domain.quote_window()

    db.ping()                                                # fail fast before charging anything
    auth = domain.authorize_payment(key, totals["total_cents"], cart["payment_method_token"])
    if not auth["approved"]:
        metric("PaymentDeclined")
        return _error(402, "PAYMENT_DECLINED", "The payment method was declined; no order was created.",
                      request_id, reason=auth["reason"])

    order_id = domain.new_order_id(key)
    status = "PAYMENT_AUTHORIZED"
    created = domain.envelope("OrderCreated", order_id, 1, {
        "order_id": order_id, "store_id": cart["store_id"], "consumer_id": cart["consumer_id"],
        "items": cart["items"], "total_cents": totals["total_cents"], "payment_intent_id": auth["intent_id"],
        "window_start": window_start.isoformat(), "window_end": window_end.isoformat(),
    })
    body_out = {
        "order_id": order_id, "status": status, "currency": "USD", **totals,
        "payment_intent_id": auth["intent_id"],
        "quoted_window": {"start": window_start.isoformat(), "end": window_end.isoformat()},
        "links": {"self": f"/v1/orders/{order_id}"},
    }
    try:
        with db.transaction() as con:
            con.run("INSERT INTO idempotency_keys (idem_key, request_hash, order_id, response_code, response_body) "
                    "VALUES (:k, :h, CAST(:o AS uuid), 201, CAST(:b AS jsonb))",
                    k=key, h=req_hash, o=order_id, b=json.dumps(body_out))
            con.run("INSERT INTO orders (order_id, consumer_id, store_id, status, subtotal_cents, fees_cents, "
                    "tax_cents, total_cents, payment_intent_id, delivery_address, window_start, window_end) "
                    "VALUES (CAST(:o AS uuid), :c, :s, :st, :sub, :fee, :tax, :tot, :pi, CAST(:addr AS jsonb), "
                    ":ws, :we)",
                    o=order_id, c=cart["consumer_id"], s=cart["store_id"], st=status,
                    sub=totals["subtotal_cents"], fee=totals["fees_cents"], tax=totals["tax_cents"],
                    tot=totals["total_cents"], pi=auth["intent_id"], addr=json.dumps(cart["delivery_address"]),
                    ws=window_start, we=window_end)
            for it in cart["items"]:
                con.run("INSERT INTO order_items VALUES (CAST(:o AS uuid), :n, :i, :nm, :q, :p)",
                        o=order_id, n=it["line_no"], i=it["item_id"], nm=it["name"], q=it["quantity"],
                        p=it["unit_price_cents"])
            con.run("INSERT INTO order_state_history (order_id, from_status, to_status, reason) VALUES "
                    "(CAST(:o AS uuid), NULL, 'CREATED', 'checkout'), "
                    "(CAST(:o AS uuid), 'CREATED', 'PAYMENT_AUTHORIZED', 'payment authorized')", o=order_id)
            con.run("INSERT INTO outbox (event_id, aggregate_id, event_type, payload) VALUES "
                    "(CAST(:e AS uuid), CAST(:o AS uuid), :t, CAST(:p AS jsonb))",
                    e=created["event_id"], o=order_id, t=created["event_type"], p=json.dumps(created))
    except DatabaseError as exc:
        if db.is_unique_violation(exc):                      # concurrent duplicate of the same key
            existing = _lookup_idempotency(key)
            if existing:
                return _replay(existing, req_hash, request_id)
        raise

    _chaos(context)                                          # Scenario A: crash between commit and reply
    published = publish([created])
    elapsed = (time.perf_counter() - started) * 1000
    metric("OrdersCreated")
    metric("CheckoutLatency", elapsed, "Milliseconds")
    log("INFO", "order_created", order_id=order_id, idempotency_key=key, total_cents=totals["total_cents"],
        published=bool(published), latency_ms=round(elapsed, 1))
    return _response(201, body_out, {"location": f"/v1/orders/{order_id}"}, request_id)


def get_order(order_id: str, request_id: str) -> dict:
    if not UUID_RE.match(order_id or ""):
        return _error(400, "INVALID_ORDER_ID", "orderId must be a UUID.", request_id)
    orders = db.query("SELECT order_id, consumer_id, store_id, status, currency, subtotal_cents, fees_cents, "
                      "tax_cents, total_cents, payment_intent_id, delivery_address, window_start, window_end, "
                      "cancel_reason, version, created_at, updated_at FROM orders "
                      "WHERE order_id = CAST(:o AS uuid)", o=order_id)
    if not orders:
        return _error(404, "ORDER_NOT_FOUND", "No order with this id.", request_id)
    items = db.query("SELECT line_no, item_id, name, quantity, unit_price_cents FROM order_items "
                     "WHERE order_id = CAST(:o AS uuid) ORDER BY line_no", o=order_id)
    history = db.query("SELECT from_status, to_status, reason, at FROM order_state_history "
                       "WHERE order_id = CAST(:o AS uuid) ORDER BY id", o=order_id)
    return _response(200, {**orders[0], "items": items, "state_history": history}, request_id=request_id)


def api_handler(event, context):
    request_id = getattr(context, "aws_request_id", "local")
    http = event.get("requestContext", {}).get("http", {})
    method, path = http.get("method", "GET"), event.get("rawPath", "/")
    headers = {k.lower(): v for k, v in (event.get("headers") or {}).items()}
    try:
        if method == "GET" and path == "/health":
            deep = (event.get("queryStringParameters") or {}).get("deep") in ("1", "true")
            if deep:
                db.ping()
            return _response(200, {"status": "ok", "service": "order-service", "deep": deep}, request_id=request_id)
        if method == "POST" and path == "/v1/orders":
            raw = event.get("body") or "{}"
            if event.get("isBase64Encoded"):
                raw = base64.b64decode(raw).decode()
            try:
                body = json.loads(raw)
            except json.JSONDecodeError:
                return _error(400, "INVALID_JSON", "Body is not valid JSON.", request_id)
            key = domain.validate_idempotency_key(headers.get("idempotency-key"))
            return place_order(key, body, request_id, context)
        if method == "GET" and path.startswith("/v1/orders/"):
            return get_order((event.get("pathParameters") or {}).get("orderId") or path.rsplit("/", 1)[-1],
                             request_id)
        return _error(404, "NOT_FOUND", f"No route for {method} {path}", request_id)
    except domain.ValidationError as exc:
        return _error(400, "VALIDATION_ERROR", str(exc), request_id, field=exc.field)
    except db.DatabaseUnavailable as exc:
        log("ERROR", "database_unavailable", error=str(exc), path=path)
        return _unavailable(request_id)


# --------------------------------------------------------------------- merchant events (inbox)
def apply_merchant_event(ev: dict) -> str:
    etype = ev.get("event_type")
    if etype not in domain.MERCHANT_TRANSITIONS:
        return "ignored"
    order_id = ev["aggregate_id"]
    allowed, target = domain.MERCHANT_TRANSITIONS[etype]
    out: list[dict] = []
    with db.transaction() as con:
        if not con.run("INSERT INTO processed_events (event_id, event_type) VALUES (CAST(:e AS uuid), :t) "
                       "ON CONFLICT DO NOTHING RETURNING event_id", e=ev["event_id"], t=etype):
            return "duplicate"
        rows = con.run("SELECT status, version, payment_intent_id FROM orders WHERE order_id = CAST(:o AS uuid) "
                       "FOR UPDATE", o=order_id)
        if not rows:
            return "unknown_order"
        status, version, intent = rows[0]
        if status not in allowed:
            return "stale"
        steps = [(status, target)]
        if status == "PAYMENT_AUTHORIZED" and target != "SENT_TO_MERCHANT":
            steps = [(status, "SENT_TO_MERCHANT"), ("SENT_TO_MERCHANT", target)]  # transmission implied
        reason = (ev.get("payload") or {}).get("reason")
        new_version = version + len(steps)
        con.run("UPDATE orders SET status = :t, version = :v, updated_at = now(), "
                "cancel_reason = COALESCE(:r, cancel_reason) WHERE order_id = CAST(:o AS uuid)",
                t=target, v=new_version, r=reason if target == "CANCELLED" else None, o=order_id)
        for frm, to in steps:
            con.run("INSERT INTO order_state_history (order_id, from_status, to_status, reason, event_id) "
                    "VALUES (CAST(:o AS uuid), :f, :t, :r, CAST(:e AS uuid))",
                    o=order_id, f=frm, t=to, r=etype if to != "CANCELLED" else f"{etype}: {reason}", e=ev["event_id"])
        if target in ("CONFIRMED", "CANCELLED"):
            out_type = "OrderConfirmed" if target == "CONFIRMED" else "OrderCancelled"
            payload = {"order_id": order_id, "status": target}
            if target == "CANCELLED":
                payload.update(reason=reason, payment_action="VOID", payment_intent_id=intent)
            out_ev = domain.envelope(out_type, order_id, new_version, payload)
            con.run("INSERT INTO outbox (event_id, aggregate_id, event_type, payload) VALUES "
                    "(CAST(:e AS uuid), CAST(:o AS uuid), :t, CAST(:p AS jsonb)) ON CONFLICT (event_id) DO NOTHING",
                    e=out_ev["event_id"], o=order_id, t=out_type, p=json.dumps(out_ev))
            out.append(out_ev)
    publish(out)
    metric("OrderTransitions")
    log("INFO", "order_transition", order_id=order_id, event_type=etype, to=target)
    return "applied"


def events_handler(event, context):
    failures, db_down = [], False
    for record in event.get("Records", []):
        if db_down:
            failures.append(record["messageId"])
            continue
        try:
            outcome = apply_merchant_event(json.loads(record["body"]))
            log("INFO", "merchant_event", message_id=record["messageId"], outcome=outcome)
        except db.DatabaseUnavailable as exc:
            db_down = True
            failures.append(record["messageId"])
            log("ERROR", "database_unavailable", error=str(exc), stage="events")
        except Exception as exc:  # noqa: BLE001 - poison message: retried, then DLQ
            failures.append(record["messageId"])
            log("ERROR", "event_failed", message_id=record["messageId"], error=repr(exc))
    if failures:
        metric("EventBatchFailures", len(failures))
    return {"batchItemFailures": [{"itemIdentifier": m} for m in failures]}


# ---------------------------------------------------------------------------- outbox relay
def relay_handler(event=None, context=None):
    try:
        with db.transaction() as con:
            rows = con.run("SELECT payload FROM outbox WHERE published_at IS NULL ORDER BY id LIMIT 50 "
                           "FOR UPDATE SKIP LOCKED")
            events = [r[0] if isinstance(r[0], dict) else json.loads(r[0]) for r in rows]
        sent = publish(events)
        stats = db.query("SELECT count(*) AS pending, "
                         "COALESCE(EXTRACT(EPOCH FROM now() - min(created_at)), 0) AS oldest "
                         "FROM outbox WHERE published_at IS NULL")[0]
    except db.DatabaseUnavailable as exc:
        log("ERROR", "database_unavailable", error=str(exc), stage="relay")
        metric("DbUnavailable")
        return {"published": 0, "error": "database_unavailable"}
    metric("OutboxPublished", len(sent))
    metric("OutboxPending", int(stats["pending"]))
    metric("OutboxOldestAgeSeconds", float(stats["oldest"]), "Seconds")
    log("INFO", "outbox_relay", published=len(sent), pending=int(stats["pending"]))
    return {"published": len(sent), "pending": int(stats["pending"])}


# ----------------------------------------------------------------------------------- admin
def admin_handler(event, context=None):
    action = (event or {}).get("action", "stats")
    if action == "migrate":
        sql = Path(__file__).with_name("schema.sql").read_text()
        statements = [s.strip() for s in re.sub(r"--[^\n]*", "", sql).split(";") if s.strip()]
        with db.transaction() as con:
            for stmt in statements:
                con.run(stmt)
        log("INFO", "migrated", statements=len(statements))
        return {"migrated": len(statements)}
    if action == "stats":
        by_status = db.query("SELECT status, count(*) AS n FROM orders GROUP BY status ORDER BY status")
        one = lambda sql: db.query(sql)[0]["n"]  # noqa: E731
        return to_jsonable({
            "orders_by_status": {r["status"]: r["n"] for r in by_status},
            "orders_total": one("SELECT count(*) AS n FROM orders"),
            "idempotency_keys": one("SELECT count(*) AS n FROM idempotency_keys"),
            "duplicate_payment_intents": one("SELECT count(*) AS n FROM (SELECT payment_intent_id FROM orders "
                                             "GROUP BY 1 HAVING count(*) > 1) d"),
            "outbox_pending": one("SELECT count(*) AS n FROM outbox WHERE published_at IS NULL"),
            "outbox_published": one("SELECT count(*) AS n FROM outbox WHERE published_at IS NOT NULL"),
            "processed_events": one("SELECT count(*) AS n FROM processed_events"),
        })
    if action == "verify":
        keys = event.get("idempotency_keys", [])
        rows = db.query("SELECT k.idem_key, o.order_id, o.status FROM idempotency_keys k "
                        "JOIN orders o USING (order_id) WHERE k.idem_key = ANY(:keys)", keys=keys) if keys else []
        found = {r["idem_key"]: {"order_id": str(r["order_id"]), "status": r["status"]} for r in rows}
        return {"requested": len(keys), "found": len(found), "missing": [k for k in keys if k not in found],
                "orders": found}
    raise ValueError(f"unknown action {action}")
