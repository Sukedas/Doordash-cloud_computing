#### Local emulation — request flow (functional check only)

_Captured 2026-12-01 04:02:47 UTC against `http://127.0.0.1:8080`._

Order `c817c594-1808-583a-b30a-2ed8f8e3cebe` was **CONFIRMED** when polled 0.3 s after the API
returned 201 (steps 3-5 ran in between; evidence 2 measures the asynchronous completion time precisely).

| Time after polling started | Status observed by the client |
|---|---|
| t+0.00 s | CONFIRMED |

**1. Health check (deep, includes RDS)** — `GET /health?deep=true` → **200** in 11 ms

```json
{
  "status": "ok",
  "service": "order-service",
  "deep": true
}
```

**2. Place order** — `POST /v1/orders` → **201** in 155 ms

Request:

```json
{"Idempotency-Key": "demo-fb0b9e309b134ae99c29b430", "consumer_id": "consumer-0007", "store_id": "store-001", "payment_method_token": "tok_visa", "delivery_address": {"line1": "Cra 7 # 40-62", "city": "Bogota", "country": "CO"}, "items": [{"item_id": "fries", "name": "Fries", "quantity": 3, "unit_price_cents": 450}, {"item_id": "salad", "name": "Garden Salad", "quantity": 1, "unit_price_cents": 900}]}
```

Response headers: `{"location": "/v1/orders/c817c594-1808-583a-b30a-2ed8f8e3cebe"}`

```json
{
  "order_id": "c817c594-1808-583a-b30a-2ed8f8e3cebe",
  "status": "PAYMENT_AUTHORIZED",
  "currency": "USD",
  "subtotal_cents": 2250,
  "fees_cents": 524,
  "tax_cents": 180,
  "total_cents": 2954,
  "payment_intent_id": "pi_4ae0cfce75a775d544195288",
  "quoted_window": {
    "start": "2026-12-01T04:32:46.110498+00:00",
    "end": "2026-12-01T04:47:46.110498+00:00"
  },
  "links": {
    "self": "/v1/orders/c817c594-1808-583a-b30a-2ed8f8e3cebe"
  }
}
```

**3. Client retry with the same Idempotency-Key (replay, no second order)** — `POST /v1/orders` → **201** in 204 ms

Response headers: `{"idempotent-replay": "true"}`

```json
{
  "links": {
    "self": "/v1/orders/c817c594-1808-583a-b30a-2ed8f8e3cebe"
  },
  "status": "PAYMENT_AUTHORIZED",
  "currency": "USD",
  "order_id": "c817c594-1808-583a-b30a-2ed8f8e3cebe",
  "tax_cents": 180,
  "fees_cents": 524,
  "total_cents": 2954,
  "quoted_window": {
    "end": "2026-12-01T04:47:46.110498+00:00",
    "start": "2026-12-01T04:32:46.110498+00:00"
  },
  "subtotal_cents": 2250,
  "payment_intent_id": "pi_4ae0cfce75a775d544195288"
}
```

**4. Same key, different body (rejected)** — `POST /v1/orders` → **409** in 14 ms

```json
{
  "error": {
    "code": "IDEMPOTENCY_KEY_REUSED",
    "message": "This Idempotency-Key was already used with a different request body.",
    "retryable": false
  }
}
```

**5. Declined card (no order is created)** — `POST /v1/orders` → **402** in 125 ms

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

**6. Order after the worker consumed the message (0.3 s after creation)** — `GET /v1/orders/c817c594-1808-583a-b30a-2ed8f8e3cebe` → **200** in 2 ms

```json
{
  "order_id": "c817c594-1808-583a-b30a-2ed8f8e3cebe",
  "status": "CONFIRMED",
  "total_cents": 2954,
  "cancel_reason": null,
  "items": 2,
  "state_history": "CREATED -> PAYMENT_AUTHORIZED -> SENT_TO_MERCHANT -> CONFIRMED"
}
```

**7. Merchant rejects (closed store) -> compensation: order CANCELLED, payment VOID requested** — `GET /v1/orders/9804233a-d844-5a10-baa2-2710e4ddfef4` → **200** in 2 ms

```json
{
  "order_id": "9804233a-d844-5a10-baa2-2710e4ddfef4",
  "status": "CANCELLED",
  "total_cents": 1538,
  "cancel_reason": "store_closed",
  "items": 2,
  "state_history": "CREATED -> PAYMENT_AUTHORIZED -> SENT_TO_MERCHANT -> CANCELLED"
}
```
