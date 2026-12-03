#### Evidence 4 — Scenario B drill (AZ evacuation)

_Captured 2026-12-03 17:12 UTC._

Probe: one checkout every 0.5 s for 420 s (840 requests, single attempt each).

- First-attempt status codes: `201`×837, `503`×3
- Client-observed failure window: **1.5 s**
  (first failure t+66.6 s, last failure t+67.6 s)
- Successful checkout latency: p50 **173 ms**, p95 **191 ms**, max 5618 ms
- Failed checkouts recovered by client retry with the same key: **3 / 3**
  (recovery time p50 2.6 s, max 2.6 s)
- Data check (admin `verify`): **None / 840** acknowledged orders present in RDS,
  missing **None**, duplicate payment intents **None**

| Window | 201 | errors | success |
|---|---|---|---|
|    0-10   s | 20 | 0 | 100 % |
|   10-20   s | 20 | 0 | 100 % |
|   20-30   s | 20 | 0 | 100 % |
|   30-40   s | 20 | 0 | 100 % |
|   40-50   s | 20 | 0 | 100 % |
|   50-60   s | 20 | 0 | 100 % |
|   60-70   s | 17 | 3 | 85 % |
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
[17:05:06] Failed AZ = us-east-1a (RDS primary, MultiAZ=False, standby=None); surviving AZ = us-east-1b
[17:05:26] Step 1: evacuate compute from us-east-1a
[17:05:51] Step 1 done: all in-VPC functions run only in us-east-1b
[17:05:51]   (Floci: subnet placement is recorded by the Lambda API but has no network effect; the step checks that the re-configuration itself does not interrupt traffic)
[17:06:11] Step 2: Single-AZ RDS — reboot to reproduce the outage of the database in the failed AZ
[17:06:17]   RDS: available	us-east-1a	None	False
[17:06:17] RDS available again after 2 s (control-plane view)
[17:12:09] Step 3: AZ recovered -> rebalance functions across both AZs
[17:12:26] Final RDS placement: available	us-east-1a	None	False
[17:12:30] Stats: {"orders_by_status": {"CANCELLED": 1, "CONFIRMED": 1431}, "orders_total": 1432, "idempotency_keys": 1432, "duplicate_payment_intents": 0, "outbox_pending": 0, "outbox_published": 2864, "processed_events": 2864}
```
