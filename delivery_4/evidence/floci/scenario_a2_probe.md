Probe: one checkout every 1.0 s for 10 s (10 requests, single attempt each).

- First-attempt status codes: `201`×10
- Client-observed failure window: **0.0 s**
  (first failure t+0.0 s, last failure t+0.0 s)
- Successful checkout latency: p50 **173 ms**, p95 **229 ms**, max 254 ms
- Failed checkouts recovered by client retry with the same key: **0 / 0**
  (recovery time p50 0.0 s, max 0.0 s)
- Data check (admin `verify`): **10 / 10** acknowledged orders present in RDS,
  missing **0**, duplicate payment intents **0**

| Window | 201 | errors | success |
|---|---|---|---|
|    0-10   s | 10 | 0 | 100 % |
