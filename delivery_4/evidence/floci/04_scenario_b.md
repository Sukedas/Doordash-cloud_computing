#### Evidence 4 — Scenario B drill (AZ evacuation)

_Captured 2026-12-03 15:20 UTC._

Probe: one checkout every 0.5 s for 420 s (840 requests, single attempt each).

- First-attempt status codes: `201`×838, `503`×2
- Client-observed failure window: **1.0 s**
  (first failure t+49.5 s, last failure t+50.0 s)
- Successful checkout latency: p50 **141 ms**, p95 **152 ms**, max 1266 ms
- Failed checkouts recovered by client retry with the same key: **2 / 2**
  (recovery time p50 0.7 s, max 1.2 s)
- Data check (admin `verify`): **840 / 840** acknowledged orders present in RDS,
  missing **0**, duplicate payment intents **0**

| Window | 201 | errors | success |
|---|---|---|---|
|    0-10   s | 20 | 0 | 100 % |
|   10-20   s | 20 | 0 | 100 % |
|   20-30   s | 20 | 0 | 100 % |
|   30-40   s | 20 | 0 | 100 % |
|   40-50   s | 19 | 1 | 95 % |
|   50-60   s | 19 | 1 | 95 % |
|   60-70   s | 20 | 0 | 100 % |
|   70-80   s | 20 | 0 | 100 % |
|   80-90   s | 20 | 0 | 100 % |
|   90-100  s | 20 | 0 | 100 % |
|  100-110  s | 20 | 0 | 100 % |
|  110-120  s | 20 | 0 | 100 % |
|  120-130  s | 20 | 0 | 100 % |
|  130-140  s | 20 | 0 | 100 % |
|  140-150  s | 20 | 0 | 100 % |
|  150-160  s | 20 | 0 | 100 % |
|  160-170  s | 20 | 0 | 100 % |
|  170-180  s | 20 | 0 | 100 % |
|  180-190  s | 20 | 0 | 100 % |
|  190-200  s | 20 | 0 | 100 % |
|  200-210  s | 20 | 0 | 100 % |
|  210-220  s | 20 | 0 | 100 % |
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

```text
[15:13:46] Failed AZ = us-east-1b (RDS primary, MultiAZ=False, standby=None); surviving AZ = us-east-1a
[15:14:06] Step 1: evacuate compute from us-east-1b
[15:14:16] Step 1 done: all in-VPC functions run only in us-east-1a
[15:14:16]   (Floci: subnet placement is recorded by the Lambda API but has no network effect; the step checks that the re-configuration itself does not interrupt traffic)
[15:14:36] Step 2: Single-AZ RDS — reboot to reproduce the outage of the database in the failed AZ
[15:14:37]   RDS: available	us-east-1b	None	False
[15:14:37] RDS available again after 0 s (control-plane view)
[15:20:49] Step 3: AZ recovered -> rebalance functions across both AZs
[15:20:57] Final RDS placement: available	us-east-1b	None	False
[15:20:58] Stats: {"orders_by_status": {"CANCELLED": 1, "CONFIRMED": 1431}, "orders_total": 1432, "idempotency_keys": 1432, "duplicate_payment_intents": 0, "outbox_pending": 0, "outbox_published": 2864, "processed_events": 2864}
```
