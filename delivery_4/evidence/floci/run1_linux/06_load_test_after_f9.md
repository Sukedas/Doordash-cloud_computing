#### Evidence 6 — latency under load after the event-routing change (F9)

_Captured 2026-12-03 15:35:51 UTC against `http://localhost:4566/restapis/90ae6d9585/$default/_user_request_`._

- Requests: **300**, client concurrency **8**, duration **12.9 s**,
  throughput **23.2 req/s** (≈ 83,485 req/h).
- Status codes: `201`×300
  (429 = API Gateway / Lambda throttling of the Learner Lab quota, 503 = database unavailable).
- Sampled orders still not terminal after 120 s: **0**.

| Measurement | n | p50 ms | p95 ms | p99 ms | max ms |
|---|---|---|---|---|---|
| Checkout POST /v1/orders (201 only) | 300 | 158.7 | 291.5 | 5,225.1 | 5,355.3 |
| Async completion 201 → CONFIRMED (sampled) | 25 | 29,536.8 | 50,104.2 | 54,334.0 | 55,213.1 |

Checkout latency is measured at the client (on the Floci emulator over loopback (no Internet or cross-AZ hops: a lower bound, not an AWS latency; the SQS poller drains one batch per second)); the payment stub
adds a fixed 120 ms that stands in for the external authorization hop (C5). Asynchronous completion uses the
server-side state-history timestamps (CREATED → CONFIRMED), i.e. outbox publish + SQS + S-08 + inbox + S-06.
