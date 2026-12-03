#### Evidence 5 — Scenario C drill (database unavailable)

_Captured 2026-12-03 17:46 UTC; MultiAZ=False; extra partition hold 180s._

Probe: one checkout every 0.5 s for 510 s (1020 requests, single attempt each).

- First-attempt status codes: `201`×673, `503`×347
- Client-observed failure window: **178.2 s**
  (first failure t+33.5 s, last failure t+211.2 s)
- Successful checkout latency: p50 **175 ms**, p95 **198 ms**, max 5626 ms
- Failed checkouts recovered by client retry with the same key: **347 / 347**
  (recovery time p50 0.2 s, max 2.8 s)
- Data check (admin `verify`): **1020 / 1020** acknowledged orders present in RDS,
  missing **0**, duplicate payment intents **0**

| Window | 201 | errors | success |
|---|---|---|---|
|    0-10   s | 20 | 0 | 100 % |
|   10-20   s | 20 | 0 | 100 % |
|   20-30   s | 20 | 0 | 100 % |
|   30-40   s | 16 | 4 | 80 % |
|   40-50   s | 0 | 20 | 0 % |
|   50-60   s | 0 | 20 | 0 % |
|   60-70   s | 0 | 20 | 0 % |
|   70-80   s | 0 | 20 | 0 % |
|   80-90   s | 0 | 20 | 0 % |
|   90-100  s | 0 | 20 | 0 % |
|  100-110  s | 0 | 20 | 0 % |
|  110-120  s | 0 | 20 | 0 % |
|  120-130  s | 0 | 20 | 0 % |
|  130-140  s | 0 | 20 | 0 % |
|  140-150  s | 0 | 20 | 0 % |
|  150-160  s | 0 | 20 | 0 % |
|  160-170  s | 0 | 20 | 0 % |
|  170-180  s | 0 | 20 | 0 % |
|  180-190  s | 0 | 20 | 0 % |
|  190-200  s | 0 | 20 | 0 % |
|  200-210  s | 0 | 20 | 0 % |
|  210-220  s | 17 | 3 | 85 % |
|  220-230  s | 20 | 0 | 100 % |
|  230-240  s | 20 | 0 | 100 % |
|  240-250  s | 20 | 0 | 100 % |
|  250-260  s | 20 | 0 | 100 % |
|  260-270  s | 20 | 0 | 100 % |
|  270-280  s | 20 | 0 | 100 % |
|  280-290  s | 20 | 0 | 100 % |
|  290-300  s | 20 | 0 | 100 % |
|  300-310  s | 20 | 0 | 100 % |
|  310-320  s | 20 | 0 | 100 % |
|  320-330  s | 20 | 0 | 100 % |
|  330-340  s | 20 | 0 | 100 % |
|  340-350  s | 20 | 0 | 100 % |
|  350-360  s | 20 | 0 | 100 % |
|  360-370  s | 20 | 0 | 100 % |
|  370-380  s | 20 | 0 | 100 % |
|  380-390  s | 20 | 0 | 100 % |
|  390-400  s | 20 | 0 | 100 % |
|  400-410  s | 20 | 0 | 100 % |
|  410-420  s | 20 | 0 | 100 % |
|  420-430  s | 20 | 0 | 100 % |
|  430-440  s | 20 | 0 | 100 % |
|  440-450  s | 20 | 0 | 100 % |
|  450-460  s | 20 | 0 | 100 % |
|  460-470  s | 20 | 0 | 100 % |
|  470-480  s | 20 | 0 | 100 % |
|  480-490  s | 20 | 0 | 100 % |
|  490-500  s | 20 | 0 | 100 % |
|  500-510  s | 20 | 0 | 100 % |

```text
[17:36:50] Probe 510s; DB=dd-proto-orders MultiAZ=False hold=180s
[17:37:23] Network partition (Floci): docker pause floci-aws-rds-db-3B10842BD7B64813B5BCEAEC-63ca31 for 180s
[17:37:23] reboot-db-instance (Single-AZ: the instance is down until it restarts)
[17:37:30]   RDS: available	us-east-1a	None	False | inbox visible=6 inflight=10
[17:37:30] RDS reports available after 4 s
[17:37:30]   floci-aws-rds-db-3B10842BD7B64813B5BCEAEC-63ca31 paused (database unreachable)
[17:40:24] Network partition healed after 180s
[17:46:57] After recovery: inbox visible=0 inflight=0; stats={"orders_by_status": {"CANCELLED": 1, "CONFIRMED": 4309}, "orders_total": 4310, "idempotency_keys": 4310, "duplicate_payment_intents": 0, "outbox_pending": 0, "outbox_published": 8620, "processed_events": 8620}
[17:46:57] Alarm states:
dd-proto-merchant-orders-dlq-not-empty	OK	2026-12-03T11:52:27-05:00
dd-proto-db-unavailable	OK	2026-12-03T11:52:07-05:00
dd-proto-db-unavailable-logs	OK	2026-12-03T12:42:07-05:00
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
