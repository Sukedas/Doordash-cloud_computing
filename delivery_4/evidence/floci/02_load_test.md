#### Evidence 2 — latency under load (prototype)

_Captured 2026-12-03 16:55:24 UTC against `http://localhost:4566/restapis/546fbf76c7/$default/_user_request_`._

- Requests: **300**, client concurrency **8**, duration **13.2 s**,
  throughput **22.7 req/s** (≈ 81,672 req/h).
- Status codes: `201`×300
  (429 = API Gateway / Lambda throttling of the Learner Lab quota, 503 = database unavailable).
- Sampled orders still not terminal after 120 s: **0**.

| Measurement | n | p50 ms | p95 ms | p99 ms | max ms |
|---|---|---|---|---|---|
| Checkout POST /v1/orders (201 only) | 300 | 178.0 | 247.5 | 4,573.7 | 4,784.9 |
| Async completion 201 → CONFIRMED (sampled) | 25 | 23,345.1 | 47,774.9 | 48,772.2 | 48,974.4 |

Checkout latency is measured at the client (on the Floci emulator over loopback (no Internet or cross-AZ hops: a lower bound, not an AWS latency; the SQS poller drains one batch per second)); the payment stub
adds a fixed 120 ms that stands in for the external authorization hop (C5). Asynchronous completion uses the
server-side state-history timestamps (CREATED → CONFIRMED), i.e. outbox publish + SQS + S-08 + inbox + S-06.
