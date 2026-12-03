#### Evidence 1 — complete request flow through the vertical slice

_Captured 2026-12-03 15:00:58 UTC against `http://localhost:4566/restapis/90ae6d9585/$default/_user_request_`._

Order `8cfa4c36-59d5-567a-94b6-4c9520018ef8` was **CONFIRMED** when polled 4.7 s after the API
returned 201 (steps 3-5 ran in between; evidence 2 measures the asynchronous completion time precisely).

| Time after polling started | Status observed by the client |
|---|---|
| t+0.01 s | PAYMENT_AUTHORIZED |
| t+4.61 s | CONFIRMED |

**1. Health check (deep, includes RDS)** — `GET /health?deep=true` → **200** in 11 ms

```json
{
  "status": "ok",
  "service": "order-service",
  "deep": true
}
```

**2. Place order** — `POST /v1/orders` → **201** in 223 ms

Request:

```json
{"Idempotency-Key": "demo-822a436cfc85476e9ce2dceb", "consumer_id": "consumer-0007", "store_id": "store-001", "payment_method_token": "tok_visa", "delivery_address": {"line1": "Cra 7 # 40-62", "city": "Bogota", "country": "CO"}, "items": [{"item_id": "fries", "name": "Fries", "quantity": 3, "unit_price_cents": 450}, {"item_id": "salad", "name": "Garden Salad", "quantity": 1, "unit_price_cents": 900}]}
```

Response headers: `{"location": "/v1/orders/8cfa4c36-59d5-567a-94b6-4c9520018ef8"}`

```json
{
  "order_id": "8cfa4c36-59d5-567a-94b6-4c9520018ef8",
  "status": "PAYMENT_AUTHORIZED",
  "currency": "USD",
  "subtotal_cents": 2250,
  "fees_cents": 524,
  "tax_cents": 180,
  "total_cents": 2954,
  "payment_intent_id": "pi_6cb0e7641c4133ba3c77a5c5",
  "quoted_window": {
    "start": "2026-12-03T15:30:49.343554+00:00",
    "end": "2026-12-03T15:45:49.343554+00:00"
  },
  "links": {
    "self": "/v1/orders/8cfa4c36-59d5-567a-94b6-4c9520018ef8"
  }
}
```

**3. Client retry with the same Idempotency-Key (replay, no second order)** — `POST /v1/orders` → **201** in 6 ms

Response headers: `{"idempotent-replay": "true"}`

```json
{
  "links": {
    "self": "/v1/orders/8cfa4c36-59d5-567a-94b6-4c9520018ef8"
  },
  "status": "PAYMENT_AUTHORIZED",
  "currency": "USD",
  "order_id": "8cfa4c36-59d5-567a-94b6-4c9520018ef8",
  "tax_cents": 180,
  "fees_cents": 524,
  "total_cents": 2954,
  "quoted_window": {
    "end": "2026-12-03T15:45:49.343554+00:00",
    "start": "2026-12-03T15:30:49.343554+00:00"
  },
  "subtotal_cents": 2250,
  "payment_intent_id": "pi_6cb0e7641c4133ba3c77a5c5"
}
```

**4. Same key, different body (rejected)** — `POST /v1/orders` → **409** in 5 ms

```json
{
  "error": {
    "code": "IDEMPOTENCY_KEY_REUSED",
    "message": "This Idempotency-Key was already used with a different request body.",
    "retryable": false
  }
}
```

**5. Declined card (no order is created)** — `POST /v1/orders` → **402** in 126 ms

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

**6. Order after the worker consumed the message (4.7 s after creation)** — `GET /v1/orders/8cfa4c36-59d5-567a-94b6-4c9520018ef8` → **200** in 10 ms

```json
{
  "order_id": "8cfa4c36-59d5-567a-94b6-4c9520018ef8",
  "status": "CONFIRMED",
  "total_cents": 2954,
  "cancel_reason": null,
  "items": 2,
  "state_history": "CREATED -> PAYMENT_AUTHORIZED -> SENT_TO_MERCHANT -> CONFIRMED"
}
```

**7. Merchant rejects (closed store) -> compensation: order CANCELLED, payment VOID requested** — `GET /v1/orders/b37573f4-6415-5111-ab03-b7514a2faf8c` → **200** in 8 ms

```json
{
  "order_id": "b37573f4-6415-5111-ab03-b7514a2faf8c",
  "status": "CANCELLED",
  "total_cents": 1538,
  "cancel_reason": "store_closed",
  "items": 2,
  "state_history": "CREATED -> PAYMENT_AUTHORIZED -> SENT_TO_MERCHANT -> CANCELLED"
}
```
