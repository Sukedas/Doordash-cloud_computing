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
