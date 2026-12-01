#### Local emulation — load run (functional check only; latencies not representative)

_Captured 2026-12-01 03:52:54 UTC against `http://127.0.0.1:8080`._

- Requests: **200**, client concurrency **4**, duration **46.5 s**,
  throughput **4.3 req/s** (≈ 15,469 req/h).
- Status codes: `201`×200
  (429 = API Gateway / Lambda throttling of the Learner Lab quota, 503 = database unavailable).
- Sampled orders still not terminal after 120 s: **0**.

| Measurement | n | p50 ms | p95 ms | p99 ms | max ms |
|---|---|---|---|---|---|
| Checkout POST /v1/orders (201 only) | 200 | 925.7 | 1,117.3 | 1,178.2 | 1,180.7 |
| Async completion 201 → CONFIRMED (sampled) | 25 | 10,256.5 | 14,458.3 | 14,590.1 | 14,623.9 |

Checkout latency is measured at the client (includes the Internet round trip to API Gateway); the payment stub
adds a fixed 120 ms that stands in for the external authorization hop (C5). Asynchronous completion uses the
server-side state-history timestamps (CREATED → CONFIRMED), i.e. outbox publish + SQS + S-08 + inbox + S-06.
