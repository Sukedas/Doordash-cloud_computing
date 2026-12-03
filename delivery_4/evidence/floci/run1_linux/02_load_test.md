#### Evidence 2 — latency under load (prototype)

_Captured 2026-12-03 15:02:31 UTC against `http://localhost:4566/restapis/90ae6d9585/$default/_user_request_`._

- Requests: **300**, client concurrency **8**, duration **11.3 s**,
  throughput **26.6 req/s** (≈ 95,620 req/h).
- Status codes: `201`×300
  (429 = API Gateway / Lambda throttling of the Learner Lab quota, 503 = database unavailable).
- Sampled orders still not terminal after 120 s: **0**.

| Measurement | n | p50 ms | p95 ms | p99 ms | max ms |
|---|---|---|---|---|---|
| Checkout POST /v1/orders (201 only) | 300 | 147.9 | 207.1 | 3,990.8 | 4,244.8 |
| Async completion 201 → CONFIRMED (sampled) | 25 | 33,845.7 | 57,410.7 | 58,935.5 | 59,358.5 |

Checkout latency is measured at the client (includes the Internet round trip to API Gateway); the payment stub
adds a fixed 120 ms that stands in for the external authorization hop (C5). Asynchronous completion uses the
server-side state-history timestamps (CREATED → CONFIRMED), i.e. outbox publish + SQS + S-08 + inbox + S-06.
