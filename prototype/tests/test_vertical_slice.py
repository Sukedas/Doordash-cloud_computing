"""End-to-end tests of the vertical slice logic: API -> RDS + outbox -> SQS -> worker -> inbox -> S-06."""
import json

from conftest import Ctx, api, drain, new_key, order_body


def test_health(svc):
    assert api(svc, "GET", "/health")[0] == 200
    assert api(svc, "GET", "/health", query={"deep": "true"})[0] == 200


def test_checkout_creates_order_and_publishes_event(svc, aws):
    status, headers, body = api(svc, "POST", "/v1/orders", order_body(), key=new_key())
    assert status == 201
    assert body["status"] == "PAYMENT_AUTHORIZED"
    assert body["subtotal_cents"] == 2950 and body["total_cents"] == 2950 + 299 + 295 + 236
    msgs = drain(aws["sqs"], aws["merchant"])
    assert [json.loads(m["body"])["event_type"] for m in msgs] == ["OrderCreated"]
    stats = svc.admin_handler({"action": "stats"})
    assert stats["orders_total"] == 1 and stats["outbox_pending"] == 0


def test_idempotent_replay_and_conflict(svc, aws):
    key = new_key()
    s1, _, b1 = api(svc, "POST", "/v1/orders", order_body(), key=key)
    s2, h2, b2 = api(svc, "POST", "/v1/orders", order_body(), key=key)
    assert (s1, s2) == (201, 201) and b1 == b2 and h2.get("idempotent-replay") == "true"
    other = order_body()
    other["items"][0]["quantity"] = 3
    assert api(svc, "POST", "/v1/orders", other, key=key)[0] == 409
    assert svc.admin_handler({"action": "stats"})["orders_total"] == 1


def test_validation_and_decline(svc):
    assert api(svc, "POST", "/v1/orders", order_body())[0] == 400                    # no Idempotency-Key
    bad = order_body()
    bad["items"] = []
    assert api(svc, "POST", "/v1/orders", bad, key=new_key())[0] == 400
    status, _, body = api(svc, "POST", "/v1/orders", order_body(token="tok_decline"), key=new_key())
    assert status == 402 and body["error"]["code"] == "PAYMENT_DECLINED"
    assert svc.admin_handler({"action": "stats"})["orders_total"] == 0                # no order without auth


def test_crash_after_commit_is_recovered_by_retry_and_relay(svc, aws, monkeypatch):
    key = new_key()
    monkeypatch.setenv("CHAOS_MODE", "crash_after_commit")
    monkeypatch.setenv("CHAOS_RATE", "1")
    try:
        api(svc, "POST", "/v1/orders", order_body(), key=key)
        raise AssertionError("chaos did not fire")
    except RuntimeError:
        pass
    assert drain(aws["sqs"], aws["merchant"]) == []                                  # nothing published yet
    monkeypatch.setenv("CHAOS_MODE", "none")
    status, headers, _ = api(svc, "POST", "/v1/orders", order_body(), key=key)        # client retry
    assert status == 201 and headers.get("idempotent-replay") == "true"
    assert svc.relay_handler({}, Ctx()) == {"published": 1, "pending": 0}             # outbox relay
    assert len(drain(aws["sqs"], aws["merchant"])) == 1
    stats = svc.admin_handler({"action": "stats"})
    assert stats["orders_total"] == 1 and stats["duplicate_payment_intents"] == 0


def test_full_async_flow_confirmed_and_duplicates(svc, worker, aws):
    _, _, created = api(svc, "POST", "/v1/orders", order_body(), key=new_key())
    batch = drain(aws["sqs"], aws["merchant"])
    assert worker.handler({"Records": batch}, Ctx()) == {"batchItemFailures": []}
    inbox = drain(aws["sqs"], aws["inbox"])
    assert [json.loads(m["body"])["event_type"] for m in inbox] == ["OrderTransmitted", "MerchantOrderAccepted"]
    # Deliver the inbox twice and out of order: idempotent + state-machine safe.
    records = list(reversed(inbox)) + inbox
    assert svc.events_handler({"Records": records}, Ctx()) == {"batchItemFailures": []}
    status, _, order = api(svc, "GET", f"/v1/orders/{created['order_id']}",
                           path_params={"orderId": created["order_id"]})
    assert status == 200 and order["status"] == "CONFIRMED"
    assert [h["to_status"] for h in order["state_history"]] == [
        "CREATED", "PAYMENT_AUTHORIZED", "SENT_TO_MERCHANT", "CONFIRMED"]
    # A redelivered OrderCreated re-emits the same events, which S-06 ignores.
    assert worker.handler({"Records": batch}, Ctx()) == {"batchItemFailures": []}
    again = drain(aws["sqs"], aws["inbox"])
    assert {json.loads(m["body"])["event_id"] for m in again} == {json.loads(m["body"])["event_id"] for m in inbox}
    svc.events_handler({"Records": again}, Ctx())
    assert svc.admin_handler({"action": "stats"})["orders_by_status"] == {"CONFIRMED": 1}
    # OrderConfirmed went through the outbox to the order-events queue, not to the merchant queue (F9);
    # if a legacy deployment still delivers it to S-08, the worker acknowledges and ignores it.
    assert drain(aws["sqs"], aws["merchant"]) == []
    confirmed = drain(aws["sqs"], aws["order_events"])
    assert [json.loads(m["body"])["event_type"] for m in confirmed] == ["OrderConfirmed"]
    assert worker.handler({"Records": confirmed}, Ctx()) == {"batchItemFailures": []}


def test_merchant_rejection_cancels_order(svc, worker, aws):
    _, _, created = api(svc, "POST", "/v1/orders", order_body(store="store-closed-007"), key=new_key())
    worker.handler({"Records": drain(aws["sqs"], aws["merchant"])}, Ctx())
    svc.events_handler({"Records": drain(aws["sqs"], aws["inbox"])}, Ctx())
    _, _, order = api(svc, "GET", f"/v1/orders/{created['order_id']}", path_params={"orderId": created["order_id"]})
    assert order["status"] == "CANCELLED" and order["cancel_reason"] == "store_closed"
    cancelled = json.loads(drain(aws["sqs"], aws["order_events"])[0]["body"])
    assert cancelled["event_type"] == "OrderCancelled" and cancelled["payload"]["payment_action"] == "VOID"


def test_worker_failure_reports_partial_batch(worker, aws, monkeypatch, svc):
    api(svc, "POST", "/v1/orders", order_body(), key=new_key())
    batch = drain(aws["sqs"], aws["merchant"])
    monkeypatch.setenv("WORKER_FAIL_RATE", "1")
    result = worker.handler({"Records": batch}, Ctx())
    assert result == {"batchItemFailures": [{"itemIdentifier": batch[0]["messageId"]}]}


def test_database_unavailable_returns_503_and_batch_failures(svc, aws, monkeypatch):
    import db
    _, _, created = api(svc, "POST", "/v1/orders", order_body(), key=new_key())
    monkeypatch.setenv("DB_PORT", "1")                                                 # nothing listens there
    monkeypatch.setenv("DB_TIMEOUT_SECONDS", "1")
    db.reset()
    status, headers, body = api(svc, "POST", "/v1/orders", order_body(), key=new_key())
    assert status == 503 and headers["retry-after"] == "5" and body["error"]["retryable"] is True
    assert api(svc, "GET", "/health", query={"deep": "1"})[0] == 503
    assert api(svc, "GET", "/health")[0] == 200                                        # liveness is DB-independent
    records = [{"messageId": f"m{i}", "body": json.dumps({"event_id": f"00000000-0000-0000-0000-00000000000{i}",
                                                          "event_type": "MerchantOrderAccepted",
                                                          "aggregate_id": created["order_id"]})}
               for i in range(3)]
    assert svc.events_handler({"Records": records}, Ctx()) == {
        "batchItemFailures": [{"itemIdentifier": "m0"}, {"itemIdentifier": "m1"}, {"itemIdentifier": "m2"}]}
    assert svc.relay_handler({}, Ctx())["error"] == "database_unavailable"


def test_admin_verify(svc):
    key = new_key()
    api(svc, "POST", "/v1/orders", order_body(), key=key)
    result = svc.admin_handler({"action": "verify", "idempotency_keys": [key, "missing-key-123"]})
    assert result["found"] == 1 and result["missing"] == ["missing-key-123"]
