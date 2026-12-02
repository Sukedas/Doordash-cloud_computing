Probe: one checkout every 0.5 s for 60 s (120 requests, single attempt each).

- First-attempt status codes: `201`×59, `503`×61
- Client-observed failure window: **30.5 s**
  (first failure t+15.0 s, last failure t+45.0 s)
- Successful checkout latency: p50 **133 ms**, p95 **137 ms**, max 160 ms
- Failed checkouts recovered by client retry with the same key: **61 / 61**
  (recovery time p50 0.9 s, max 1.3 s)
- Data check (SQL on the local database after all local runs; admin `verify` needs AWS): **734 orders, 734 distinct payment intents, 0 unpublished outbox rows**,
  i.e. no acknowledged order missing and no duplicate charge

| Window | 201 | errors | success |
|---|---|---|---|
|    0-10   s | 20 | 0 | 100 % |
|   10-20   s | 10 | 10 | 50 % |
|   20-30   s | 0 | 20 | 0 % |
|   30-40   s | 0 | 20 | 0 % |
|   40-50   s | 9 | 11 | 45 % |
|   50-60   s | 20 | 0 | 100 % |
