# Speaker notes — Final presentation (≈ 15 minutes, 18 slides)

Timing: ≈ 50 s per slide; slides 5, 11, 14 and 15 deserve ≈ 1.5 min. Every member must be able to present any slide —
the professor questions each member individually.

| # | Presenter | Time | Key message (say this) | Numbers to remember |
|---|---|---|---|---|
| 1 | Daniel | 0:20 | We designed, built and broke a DoorDash-style platform; the question is whether the design holds. | — |
| 2 | Daniel | 0:50 | An order is a 40-minute distributed state machine with four parties, peaked demand, telemetry-heavy writes and external rate limits. | 3.17 B orders/yr, 2.9× peak, 73 % GPS, 300 req/min POS |
| 3 | Daniel | 0:50 | 12 FRs and 19 NFRs; the four that drive the architecture: checkout p95, 99.9 %, RPO 0, strong consistency for money. | p95 < 1.5 s, 43.8 min/month, RPO 0, DC loss ≤ 15 min |
| 4 | Daniel | 0:50 | Little's Law turns 50,000 concurrent orders into 75,000 orders/h; footprints give the request rates. | 21.7 M / 51.6 M req/h, 185 k users, 20× = 434 M |
| 5 | Jaider | 1:20 | 15 services by bounded context; S-06 is the single writer of the order; only 3 synchronous calls on checkout. | C3 50 ms, C4 100 ms, C5 1 s |
| 6 | Jaider | 1:00 | No distributed transactions: one local transaction + outbox, saga with compensations, idempotent consumers. | uuid5(key) |
| 7 | Jaider | 0:40 | Ten ADRs from design, eight from building and breaking the prototype. | ADR-15 and ADR-17 are the expensive ones |
| 8 | Nelson | 0:50 | Four independent active Regions sized by traffic; nothing synchronous crosses Regions. | 45/30/10/15 % |
| 9 | Nelson | 0:50 | Per-Region floors were not HA across three AZs; we now size k tasks per AZ. | 118/164 → 164/210 tasks; ρ 1.125 → 0.806 |
| 10 | Nelson | 0:40 | Compute scales by tasks; databases, connections, hot keys and quotas need explicit work. | 24 → 96 RDS clusters |
| 11 | Edward | 1:20 | Walk one order through the 10 numbered steps of the slice; the same Terraform deploys to AWS Academy or to the Floci emulator. | 5 Lambdas, 2 queues + DLQs + `order-events`, ≈ $0.05/h in AWS |
| 12 | Edward | 0:50 | Why Lambda and Terraform in the lab; what the 10 tests prove. | 10/10 pass (re-run after F9) |
| 13 | Edward | 0:50 | The slice ran on Floci: what it proves (behaviour, integrity) and what it does not (AWS latency, failover time). | 300 req 0 errors, p95 248 ms; 25/25 · 4/4 · 347/347 recovered; 4,310 orders, 0 lost, 0 duplicates; run twice (Linux sandbox, Windows laptop) |
| 14 | Julián | 1:30 | Five dimensions per scenario; RPO 0 in all three. | 10 s detection, ≈ 2 min, ≈ 40 s, 31 retries |
| 15 | Julián | 1:00 | All load levels within target; only the AZ case exceeds p95 briefly; error budget 17.8 → 4.4 min. | 1.20 / 1.23 / 1.26 / 1.48 / 1.54 s |
| 16 | Nelson | 0:50 | Resilience costs 4.1 %; Multi-AZ is mandatory; Proxy is the best ratio. | $67,437 / $1,121,644; +$2,636 |
| 17 | Julián | 0:50 | Eight findings from building and breaking the slice, three more from running it on the emulator; what we would do differently. | F1–F8, F9–F11 |
| 18 | Julián | 0:40 | Yes, with the revisions; lessons; next steps; questions. | — |

## Demo option (Floci on a laptop, or the lab if available)

Floci (no AWS account): before the talk `docker compose -f prototype/floci/docker-compose.yml up -d` and
`cd prototype && AWS_ENDPOINT_URL=http://localhost:4566 ./setup.sh` (≈ 3 min); during slide 13
`AWS_ENDPOINT_URL=http://localhost:4566 python3 client/demo_flow.py`. State clearly that it is an emulator.

AWS Academy:

1. Before the talk: start the Learner Lab, `cd prototype && ./setup.sh` (≈ 10 min).
2. During slide 13: `python3 client/demo_flow.py` — shows 201, the SQS message, the DynamoDB item and `CONFIRMED`.
3. After the talk: `./teardown.sh`.

If the lab is not available, use the screenshots in `delivery_4/evidence/screenshots/` and the generated evidence files.
