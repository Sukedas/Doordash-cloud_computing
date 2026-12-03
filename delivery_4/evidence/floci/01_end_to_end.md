#### Evidence 1 — complete request flow through the vertical slice

_Captured 2026-12-03 16:54:21 UTC against `http://localhost:4566/restapis/546fbf76c7/$default/_user_request_`._

Order `46a528af-8b94-5908-8e16-58690e46b4cc` was **CONFIRMED** when polled 7.2 s after the API
returned 201 (steps 3-5 ran in between; evidence 2 measures the asynchronous completion time precisely).

| Time after polling started | Status observed by the client |
|---|---|
| t+0.04 s | PAYMENT_AUTHORIZED |
| t+6.98 s | CONFIRMED |

**1. Health check (deep, includes RDS)** — `GET /health?deep=true` → **200** in 82 ms

```json
{
  "status": "ok",
  "service": "order-service",
  "deep": true
}
```

**2. Place order** — `POST /v1/orders` → **201** in 403 ms

Request:

```json
{"Idempotency-Key": "demo-b51f39f0783e4708b975205b", "consumer_id": "consumer-0007", "store_id": "store-001", "payment_method_token": "tok_visa", "delivery_address": {"line1": "Cra 7 # 40-62", "city": "Bogota", "country": "CO"}, "items": [{"item_id": "fries", "name": "Fries", "quantity": 3, "unit_price_cents": 450}, {"item_id": "salad", "name": "Garden Salad", "quantity": 1, "unit_price_cents": 900}]}
```

Response headers: `{"location": "/v1/orders/46a528af-8b94-5908-8e16-58690e46b4cc"}`

```json
{
  "order_id": "46a528af-8b94-5908-8e16-58690e46b4cc",
  "status": "PAYMENT_AUTHORIZED",
  "currency": "USD",
  "subtotal_cents": 2250,
  "fees_cents": 524,
  "tax_cents": 180,
  "total_cents": 2954,
  "payment_intent_id": "pi_bb68df937f5d143c04b95108",
  "quoted_window": {
    "start": "2026-12-03T17:24:10.361197+00:00",
    "end": "2026-12-03T17:39:10.361197+00:00"
  },
  "links": {
    "self": "/v1/orders/46a528af-8b94-5908-8e16-58690e46b4cc"
  }
}
```

**3. Client retry with the same Idempotency-Key (replay, no second order)** — `POST /v1/orders` → **201** in 26 ms

Response headers: `{"idempotent-replay": "true"}`

```json
{
  "links": {
    "self": "/v1/orders/46a528af-8b94-5908-8e16-58690e46b4cc"
  },
  "status": "PAYMENT_AUTHORIZED",
  "currency": "USD",
  "order_id": "46a528af-8b94-5908-8e16-58690e46b4cc",
  "tax_cents": 180,
  "fees_cents": 524,
  "total_cents": 2954,
  "quoted_window": {
    "end": "2026-12-03T17:39:10.361197+00:00",
    "start": "2026-12-03T17:24:10.361197+00:00"
  },
  "subtotal_cents": 2250,
  "payment_intent_id": "pi_bb68df937f5d143c04b95108"
}
```

**4. Same key, different body (rejected)** — `POST /v1/orders` → **409** in 22 ms

```json
{
  "error": {
    "code": "IDEMPOTENCY_KEY_REUSED",
    "message": "This Idempotency-Key was already used with a different request body.",
    "retryable": false
  }
}
```

**5. Declined card (no order is created)** — `POST /v1/orders` → **402** in 143 ms

```json
{
  "error": {
    "code": "PAYMENT_DECLINED",
    "message": "The payment method was declined; no order was created.",
    "retryable": false,
    "reason": "card_declined"
  }
}
```

**6. Order after the worker consumed the message (7.2 s after creation)** — `GET /v1/orders/46a528af-8b94-5908-8e16-58690e46b4cc` → **200** in 33 ms

```json
{
  "order_id": "46a528af-8b94-5908-8e16-58690e46b4cc",
  "status": "CONFIRMED",
  "total_cents": 2954,
  "cancel_reason": null,
  "items": 2,
  "state_history": "CREATED -> PAYMENT_AUTHORIZED -> SENT_TO_MERCHANT -> CONFIRMED"
}
```

**7. Merchant rejects (closed store) -> compensation: order CANCELLED, payment VOID requested** — `GET /v1/orders/4abd9d19-41ce-546f-aa6e-3289274d00d4` → **200** in 23 ms

```json
{
  "order_id": "4abd9d19-41ce-546f-aa6e-3289274d00d4",
  "status": "CANCELLED",
  "total_cents": 1538,
  "cancel_reason": "store_closed",
  "items": 2,
  "state_history": "CREATED -> PAYMENT_AUTHORIZED -> SENT_TO_MERCHANT -> CANCELLED"
}
```
