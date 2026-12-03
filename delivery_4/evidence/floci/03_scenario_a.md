#### Evidence 3 — Scenario A drills (instance failure)

_Captured 2026-12-03 17:05 UTC._

**A1 — S-06 API instance crashes after commit (30 %) then hangs (10 %) for 60 s of a 120 s probe**

Probe: one checkout every 0.5 s for 120 s (240 requests, single attempt each).

- First-attempt status codes: `0`×3, `201`×215, `500`×22
- Client-observed failure window: **78.1 s**
  (first failure t+23.5 s, last failure t+101.1 s)
- Successful checkout latency: p50 **182 ms**, p95 **7733 ms**, max 9062 ms
- Failed checkouts recovered by client retry with the same key: **25 / 25**
  (recovery time p50 0.0 s, max 0.0 s)
- Data check (admin `verify`): **240 / 240** acknowledged orders present in RDS,
  missing **0**, duplicate payment intents **0**

| Window | 201 | errors | success |
|---|---|---|---|
|    0-10   s | 20 | 0 | 100 % |
|   10-20   s | 20 | 0 | 100 % |
|   20-30   s | 16 | 4 | 80 % |
|   30-40   s | 15 | 5 | 75 % |
|   40-50   s | 16 | 4 | 80 % |
|   50-60   s | 14 | 6 | 70 % |
|   60-70   s | 18 | 2 | 90 % |
|   70-80   s | 19 | 1 | 95 % |
|   80-90   s | 18 | 2 | 90 % |
|   90-100  s | 20 | 0 | 100 % |
|  100-110  s | 19 | 1 | 95 % |
|  110-120  s | 20 | 0 | 100 % |

**A2/A3 — worker failure, DLQ redrive and backlog drain (timeline)**

```text
[16:55:55] A1 start: probe 120 s; at t+20 s inject crash_after_commit (30 %) and hang (10 %) for 60 s
[16:56:25] A1 chaos ON: crash_after_commit rate 0.3
[16:57:06] A1 chaos switched: hang rate 0.1 (instance unresponsive until the 10 s Lambda timeout)
[16:57:45] A1 chaos OFF
[16:58:02] A1 outbox after recovery: {"orders_by_status": {"CANCELLED": 1, "CONFIRMED": 549, "PAYMENT_AUTHORIZED": 2}, "orders_total": 552, "idempotency_keys": 552, "duplicate_payment_intents": 0, "outbox_pending": 0, "outbox_published": 1102, "processed_events": 1100}
[16:59:14] A1 outbox after one relay cycle: {"orders_by_status": {"CANCELLED": 1, "CONFIRMED": 551}, "orders_total": 552, "idempotency_keys": 552, "duplicate_payment_intents": 0, "outbox_pending": 0, "outbox_published": 1104, "processed_events": 1104}
[16:59:14] A2 start: worker fails every message (WORKER_FAIL_RATE=1)
[16:59:37] A2 t+10s queue visible=0 inflight=10 | DLQ=0
[16:59:50] A2 t+20s queue visible=0 inflight=10 | DLQ=0
[17:00:03] A2 t+30s queue visible=2 inflight=8 | DLQ=0
[17:00:16] A2 t+40s queue visible=0 inflight=10 | DLQ=0
[17:00:29] A2 t+50s queue visible=0 inflight=10 | DLQ=0
[17:00:42] A2 t+60s queue visible=0 inflight=10 | DLQ=0
[17:00:55] A2 t+70s queue visible=0 inflight=10 | DLQ=0
[17:01:08] A2 t+80s queue visible=2 inflight=8 | DLQ=0
[17:01:21] A2 t+90s queue visible=0 inflight=10 | DLQ=0
[17:01:34] A2 t+100s queue visible=0 inflight=10 | DLQ=0
[17:01:47] A2 t+110s queue visible=0 inflight=10 | DLQ=0
[17:02:00] A2 t+120s queue visible=0 inflight=10 | DLQ=0
[17:02:13] A2 t+130s queue visible=2 inflight=0 | DLQ=10
[17:02:20] A2 worker fixed; redriving DLQ -> source queue
task-2845f129-d8e8-4740-8d01-533f5e142a6b
[17:02:25] A2 redrive t+10s DLQ=0 queue=0/5
[17:02:38] A2 redrive t+20s DLQ=0 queue=0/0
[17:02:40] A2 stats: {"orders_by_status": {"CANCELLED": 1, "CONFIRMED": 561}, "orders_total": 562, "idempotency_keys": 562, "duplicate_payment_intents": 0, "outbox_pending": 0, "outbox_published": 1124, "processed_events": 1124}
[17:02:40] A3 start: worker concurrency = 0 (no instance can run)
[17:03:17] A3 backlog while worker down: visible=0 inflight=30
[17:03:48] A3 worker restored
[17:03:50] A3 drain t+2s visible=1 inflight=29
[17:03:57] A3 drain t+9s visible=1 inflight=21
[17:04:03] A3 drain t+15s visible=0 inflight=18
[17:04:10] A3 drain t+22s visible=0 inflight=18
[17:04:16] A3 drain t+28s visible=1 inflight=17
[17:04:23] A3 drain t+35s visible=1 inflight=11
[17:04:30] A3 drain t+42s visible=1 inflight=5
[17:04:36] A3 drain t+48s visible=0 inflight=1
[17:04:43] A3 drain t+55s visible=0 inflight=0
[17:05:00] A3 stats: {"orders_by_status": {"CANCELLED": 1, "CONFIRMED": 591}, "orders_total": 592, "idempotency_keys": 592, "duplicate_payment_intents": 0, "outbox_pending": 0, "outbox_published": 1184, "processed_events": 1184}
[17:05:00] Alarm states:
dd-proto-merchant-orders-dlq-not-empty	OK	2026-12-03T11:52:27-05:00
dd-proto-db-unavailable	OK	2026-12-03T11:52:07-05:00
dd-proto-db-unavailable-logs	OK	2026-12-03T11:52:07-05:00
dd-proto-order-admin-errors	OK	2026-12-03T11:53:57-05:00
dd-proto-rds-cpu	INSUFFICIENT_DATA	2026-12-03T11:53:31-05:00
dd-proto-order-events-errors	OK	2026-12-03T11:53:57-05:00
dd-proto-order-api-errors	OK	2026-12-03T11:53:57-05:00
dd-proto-outbox-relay-errors	OK	2026-12-03T11:53:57-05:00
dd-proto-order-inbox-dlq-not-empty	OK	2026-12-03T11:52:27-05:00
dd-proto-api-5xx	OK	2026-12-03T11:52:07-05:00
dd-proto-merchant-queue-age	OK	2026-12-03T11:52:57-05:00
dd-proto-merchant-worker-errors	OK	2026-12-03T11:53:57-05:00
dd-proto-api-p95-latency	INSUFFICIENT_DATA	2026-12-03T11:51:59-05:00
dd-proto-outbox-backlog	OK	2026-12-03T11:52:07-05:00
```
