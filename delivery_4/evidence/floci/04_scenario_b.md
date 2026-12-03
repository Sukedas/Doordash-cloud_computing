#### Evidence 4 — Scenario B drill (AZ evacuation)

_Captured 2026-12-03 17:36 UTC._

Probe: one checkout every 0.5 s for 420 s (839 requests, single attempt each).

- First-attempt status codes: `201`×835, `503`×4
- Client-observed failure window: **2.0 s**
  (first failure t+69.1 s, last failure t+70.6 s)
- Successful checkout latency: p50 **175 ms**, p95 **198 ms**, max 5578 ms
- Failed checkouts recovered by client retry with the same key: **4 / 4**
  (recovery time p50 3.1 s, max 3.2 s)
- Data check (admin `verify`): **839 / 839** acknowledged orders present in RDS,
  missing **0**, duplicate payment intents **0**

| Window | 201 | errors | success |
|---|---|---|---|
|    0-10   s | 20 | 0 | 100 % |
|   10-20   s | 20 | 0 | 100 % |
|   20-30   s | 20 | 0 | 100 % |
|   30-40   s | 20 | 0 | 100 % |
|   40-50   s | 20 | 0 | 100 % |
|   50-60   s | 20 | 0 | 100 % |
|   60-70   s | 18 | 2 | 90 % |
|   70-80   s | 18 | 2 | 90 % |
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
|  350-360  s | 19 | 0 | 100 % |
|  360-370  s | 20 | 0 | 100 % |
|  370-380  s | 20 | 0 | 100 % |
|  380-390  s | 20 | 0 | 100 % |
|  390-400  s | 20 | 0 | 100 % |
|  400-410  s | 20 | 0 | 100 % |
|  410-420  s | 20 | 0 | 100 % |

```text
[17:29:14] Failed AZ = us-east-1a (RDS primary, MultiAZ=False, standby=None); surviving AZ = us-east-1b
[17:29:35] Step 1: evacuate compute from us-east-1a
[17:30:02] Step 1 done: all in-VPC functions run only in us-east-1b
[17:30:02]   (Floci: subnet placement is recorded by the Lambda API but has no network effect; the step checks that the re-configuration itself does not interrupt traffic)
[17:30:22] Step 2: Single-AZ RDS — reboot to reproduce the outage of the database in the failed AZ
[17:30:28]   RDS: available	us-east-1a	None	False
[17:30:28] RDS available again after 2 s (control-plane view)
[17:36:24] Step 3: AZ recovered -> rebalance functions across both AZs
[17:36:43] Final RDS placement: available	us-east-1a	None	False
[17:36:46] Stats: {"orders_by_status": {"CANCELLED": 1, "CONFIRMED": 3289}, "orders_total": 3290, "idempotency_keys": 3290, "duplicate_payment_intents": 0, "outbox_pending": 0, "outbox_published": 6580, "processed_events": 6580}
```
