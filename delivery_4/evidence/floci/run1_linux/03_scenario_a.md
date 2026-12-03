#### Evidence 3 — Scenario A drills (instance failure)

_Captured 2026-12-03 15:12 UTC._

**A1 — S-06 API instance crashes after commit (30 %) then hangs (10 %) for 60 s of a 120 s probe**

Probe: one checkout every 0.5 s for 120 s (240 requests, single attempt each).

- First-attempt status codes: `0`×3, `201`×218, `500`×19
- Client-observed failure window: **61.0 s**
  (first failure t+24.5 s, last failure t+85.1 s)
- Successful checkout latency: p50 **145 ms**, p95 **1780 ms**, max 3278 ms
- Failed checkouts recovered by client retry with the same key: **22 / 22**
  (recovery time p50 0.0 s, max 0.0 s)
- Data check (admin `verify`): **240 / 240** acknowledged orders present in RDS,
  missing **0**, duplicate payment intents **0**

| Window | 201 | errors | success |
|---|---|---|---|
|    0-10   s | 20 | 0 | 100 % |
|   10-20   s | 20 | 0 | 100 % |
|   20-30   s | 16 | 4 | 80 % |
|   30-40   s | 15 | 5 | 75 % |
|   40-50   s | 18 | 2 | 90 % |
|   50-60   s | 18 | 2 | 90 % |
|   60-70   s | 18 | 2 | 90 % |
|   70-80   s | 15 | 5 | 75 % |
|   80-90   s | 18 | 2 | 90 % |
|   90-100  s | 20 | 0 | 100 % |
|  100-110  s | 20 | 0 | 100 % |
|  110-120  s | 20 | 0 | 100 % |

**A2/A3 — worker failure, DLQ redrive and backlog drain (timeline)**

```text
[15:03:53] A1 start: probe 120 s; at t+20 s inject crash_after_commit (30 %) and hang (10 %) for 60 s
[15:04:17] A1 chaos ON: crash_after_commit rate 0.3
[15:04:51] A1 chaos switched: hang rate 0.1 (instance unresponsive until the 10 s Lambda timeout)
[15:05:26] A1 chaos OFF
[15:05:54] A1 outbox after recovery: {"orders_by_status": {"CANCELLED": 1, "CONFIRMED": 551}, "orders_total": 552, "idempotency_keys": 552, "duplicate_payment_intents": 0, "outbox_pending": 0, "outbox_published": 1104, "processed_events": 1104}
[15:07:05] A1 outbox after one relay cycle: {"orders_by_status": {"CANCELLED": 1, "CONFIRMED": 551}, "orders_total": 552, "idempotency_keys": 552, "duplicate_payment_intents": 0, "outbox_pending": 0, "outbox_published": 1104, "processed_events": 1104}
[15:07:05] A2 start: worker fails every message (WORKER_FAIL_RATE=1)
[15:07:20] A2 t+10s queue visible=0 inflight=10 | DLQ=0
[15:07:30] A2 t+20s queue visible=0 inflight=10 | DLQ=0
[15:07:41] A2 t+30s queue visible=0 inflight=10 | DLQ=0
[15:07:52] A2 t+40s queue visible=0 inflight=10 | DLQ=0
[15:08:03] A2 t+50s queue visible=0 inflight=10 | DLQ=0
[15:08:14] A2 t+60s queue visible=4 inflight=6 | DLQ=0
[15:08:24] A2 t+70s queue visible=0 inflight=10 | DLQ=0
[15:08:36] A2 t+80s queue visible=0 inflight=10 | DLQ=0
[15:08:46] A2 t+90s queue visible=4 inflight=6 | DLQ=0
[15:08:57] A2 t+100s queue visible=0 inflight=10 | DLQ=0
[15:09:08] A2 t+110s queue visible=0 inflight=10 | DLQ=0
[15:09:19] A2 t+120s queue visible=0 inflight=10 | DLQ=0
[15:09:30] A2 t+130s queue visible=0 inflight=10 | DLQ=0
[15:09:41] A2 t+140s queue visible=0 inflight=10 | DLQ=0
[15:09:51] A2 t+150s queue visible=0 inflight=6 | DLQ=4
[15:10:02] A2 t+160s queue visible=0 inflight=0 | DLQ=10
[15:10:05] A2 worker fixed; redriving DLQ -> source queue
task-e04d8ff7-11d4-4b10-ab69-4241aec9317d
[15:10:06] A2 redrive t+10s DLQ=0 queue=5/5
[15:10:17] A2 redrive t+20s DLQ=0 queue=0/0
[15:10:17] A2 stats: {"orders_by_status": {"CANCELLED": 1, "CONFIRMED": 561}, "orders_total": 562, "idempotency_keys": 562, "duplicate_payment_intents": 0, "outbox_pending": 0, "outbox_published": 1124, "processed_events": 1124}
[15:10:17] A3 start: worker concurrency = 0 (no instance can run)
[15:10:49] A3 backlog while worker down: visible=0 inflight=30
[15:11:19] A3 worker restored
[15:11:20] A3 drain t+1s visible=1 inflight=29
[15:11:25] A3 drain t+6s visible=3 inflight=22
[15:11:31] A3 drain t+12s visible=0 inflight=20
[15:11:36] A3 drain t+17s visible=0 inflight=15
[15:11:42] A3 drain t+23s visible=0 inflight=12
[15:11:47] A3 drain t+28s visible=0 inflight=12
[15:11:52] A3 drain t+33s visible=0 inflight=12
[15:11:58] A3 drain t+39s visible=1 inflight=9
[15:12:03] A3 drain t+44s visible=3 inflight=0
[15:12:08] A3 drain t+49s visible=0 inflight=0
[15:12:24] A3 stats: {"orders_by_status": {"CANCELLED": 1, "CONFIRMED": 591}, "orders_total": 592, "idempotency_keys": 592, "duplicate_payment_intents": 0, "outbox_pending": 0, "outbox_published": 1184, "processed_events": 1184}
[15:12:24] Alarm states:
dd-proto-merchant-orders-dlq-not-empty	OK	1796310668
dd-proto-db-unavailable	OK	1796309538
dd-proto-order-admin-errors	OK	1796309948
dd-proto-rds-cpu	INSUFFICIENT_DATA	1796309920
dd-proto-order-events-errors	OK	1796309948
dd-proto-outbox-relay-errors	OK	1796309948
dd-proto-order-api-errors	OK	1796309948
dd-proto-order-inbox-dlq-not-empty	OK	1796309568
dd-proto-api-5xx	OK	1796309538
dd-proto-merchant-queue-age	OK	1796309588
dd-proto-merchant-worker-errors	OK	1796309948
dd-proto-api-p95-latency	INSUFFICIENT_DATA	1796309534
dd-proto-outbox-backlog	OK	1796309538
```
