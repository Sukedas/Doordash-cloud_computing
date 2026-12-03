<section class="cover">
<div class="inst">Universidad Distrital Francisco José de Caldas<br>School of Engineering · Computer Engineering Program</div>
<div>
<div class="course">Cloud Computing · Semester 2026-III</div>
<div class="bar"></div>
<div class="title">DoorDash — Cloud-Native Food Delivery Platform</div>
<div class="subtitle">Final Delivery — Final Integrated Project Report</div>
<div class="subtitle" style="font-size:11pt;margin-top:6px">From requirements to a validated, resilience-tested cloud architecture · Focus domain: Order Management, Route Optimization &amp; Notifications</div>
</div>
<div class="meta">
<table>
<tr><td><b>Team</b></td><td>Team 2</td></tr>
<tr><td><b>Members</b></td><td>Daniel Felipe Barrera Suárez<br>Jaider Camilo Carvajal Marín<br>Nelson David Posso Suárez<br>Edward Julián García Gaitán<br>Julián David Cabrera Barragán</td></tr>
<tr><td><b>Professor</b></td><td>Eng. Carlos Andrés Sierra, M.Sc.</td></tr>
<tr><td><b>Repository</b></td><td>https://github.com/Sukedas/Doordash-cloud_computing · tag <code>v1.0-final</code></td></tr>
<tr><td><b>Companion documents</b></td><td><code>group2_paper.pdf</code> · <code>group2_poster.pdf</code> · <code>group2_presentation.pdf</code></td></tr>
<tr><td><b>Date</b></td><td>December 2026</td></tr>
</table>
</div>
</section>

<!-- TOC -->

## 1. Executive Summary

This report is the single, self-contained description of the system that Team 2 designed, deployed and stress-tested during the semester: a cloud-native platform for a DoorDash-style, three-sided food delivery marketplace. It integrates the four deliveries of the course project into one **final architecture** and answers the question that closes the project — *does the proposed architecture hold under the specified workload and failure conditions?*

![Figure 1. The four-delivery arc of the project and how Delivery 4 fed back into the software and cloud designs](../../diagrams/project_arc.svg)

**The problem (Delivery 1).** Every order is a ≈ 40-minute, multi-party workflow driven by a consumer, a payment processor, a merchant and a courier (Dasher). The design point fixed by the assignment — **50,000 concurrent orders at peak**, 1,000+ restaurants, **99.9 % availability**, eventual consistency for order status and time-based delivery windows — translates into **21.7 M requests/hour on average and 51.6 M at peak** (75,000 new orders/hour; 36 M of the peak requests are GPS reports), **185,000 concurrent users**, a checkout **p95 < 1.5 s**, **RPO = 0** for orders and payments and at most **43.8 minutes of downtime per month** on the core ordering path.

**The software (Delivery 2).** Fifteen independently deployable services (S-01 – S-15) in four groups, each owning its data; the order is a state machine with a single writer (S-06) coordinated by an orchestrated **saga** and published through a **transactional outbox**; read-heavy views use **CQRS**; GPS telemetry is isolated from the transactional path. Ten ADRs record the main decisions.

**The cloud (Delivery 3).** An **active-active deployment in four AWS Regions**, each a self-contained cell of three Availability Zones running every service on **ECS Fargate** over RDS PostgreSQL Multi-AZ, DynamoDB, ElastiCache, OpenSearch, Timestream, MSK, SQS/SNS and EventBridge, with a quantified **20× growth path** (434 M requests/hour on average).

**The validation (Delivery 4 and this delivery).** A **vertical slice of order placement** built for AWS Academy — API Gateway → Lambda (S-06) → RDS PostgreSQL + outbox → SQS → worker (S-08) → DynamoDB → state machine — provisioned by Terraform, covered by **10 automated tests** and by **drills for the three failure scenarios** (instance, Availability Zone, database). The full campaign was **executed on Floci**, an open-source AWS emulator that runs the Lambda functions and PostgreSQL as real containers, with the same Terraform and scripts: **4,310 orders, 376 failed first attempts all recovered with the same key, 0 lost orders, 0 duplicate payment intents** (second of two runs, reproduced on a Windows laptop). Implementing, attacking and running it exposed **eleven findings** that the documents alone did not show (F1 – F11) and produced **eight new ADRs** (ADR-11 – ADR-18).

| Final result | Value |
|---|---:|
| Services · ADRs · requirements traced end to end | 15 · 18 · 12 FR + 19 NFR (Section 11) |
| Fargate tasks: average / peak (initial) | **164 / 210** (Delivery 3: 118 / 164) |
| Fargate tasks: average / peak (20× growth) | **960 / 2,342** (Delivery 3: 818 / 2,060) |
| Estimated checkout p95: normal / peak / during an AZ loss | **1.20 s / 1.23 s / 1.54 s** (target 1.5 s) |
| Worst checkout-path utilisation after losing one AZ at peak | **0.806** (Delivery 3: 1.125, saturated) |
| Client-visible write outage on a database failover | **≈ 40 s** with RDS Proxy (60 – 120 s without) |
| Expected downtime of the ordering path | **≈ 4.4 of 43.8 min/month** (Delivery 3 design: ≈ 17.8) |
| Monthly cost: initial / 20× (on-demand, us-east-1 prices) | **$67,437 / $1,121,644** |
| Cost of the resilience changes of Delivery 4 | **+$2,636 (+4.1 %) / +$15,810 (+1.4 %)** |
| Prototype automated tests | **10 / 10 passed** (re-run 2026-12-03) |
| Prototype on Floci: orders · failed first attempts recovered · lost / duplicated | **4,310 · 376 / 376 · 0 / 0** (Section 7.2) |

**Answer.** Yes — with the Delivery 4 revisions the architecture serves normal load, peak load and 20× growth inside the latency target, survives the loss of an instance, of an Availability Zone and of the primary database for 2 – 5 minutes **without losing an acknowledged order or charging twice**, and consumes about **10 %** of the monthly error budget. The only excursion above a target is checkout p95 ≈ 1.54 s during the few minutes after an AZ loss at peak in one Region (Section 9).

<div class="callout"><div class="callout-title">Evidence in this report</div>
Sections 7 and 8 embed the files that the prototype scripts wrote to <code>delivery_4/evidence/floci/</code> when the slice ran on the <b>Floci</b> AWS emulator. They are <b>emulator measurements, not AWS measurements</b>: functional outcomes (status codes, recovery, lost or duplicated orders) are evidence; latencies and failover durations are not compared with the AWS targets, which remain model estimates (the fidelity table in Section 7.2 says what Floci reproduces). The same scripts write to <code>delivery_4/evidence/</code> in the AWS Academy Learner Lab; the PDF is rebuilt with <code>npm run build -- final</code>. Verification that needs no deployment (automated tests, in-process emulation) is in Section 7.1 and Appendix A.</div>

## 2. Problem, Scope and Requirements

### 2.1 Business problem

DoorDash pools demand from millions of consumers and supply from millions of flexible couriers so that almost any local merchant can offer on-demand delivery within a promised time window. In fiscal year 2025 the company processed ≈ 3.17 billion orders (≈ 8.7 M per day) for more than 56 million monthly active users and more than 1 million merchants in over 40 countries, with order volume growing ≈ 23 % per year [1]. Five properties make it a hard distributed-systems problem: (1) every order is a **long-running, multi-party state machine**; (2) demand is **extremely peaked** — the dinner hour carries ≈ 2.9× the average load; (3) **dispatch and routing** are real-time optimisation problems; (4) **telemetry dominates writes** — Dashers report GPS every ≈ 5 s, ≈ 73 % of all requests; and (5) the platform depends on **systems it does not control** — merchant POS APIs with rate limits (≈ 300 requests / 60 s), payment processors and maps providers.

### 2.2 Actors and scope

| ID | Actor | Role |
|---|---|---|
| A-01 | Consumer | Browses, orders, pays, tracks and rates |
| A-02 | Merchant staff | Confirms and prepares orders; maintains menus, hours, availability |
| A-03 | Dasher | Goes online, accepts offers, picks up and delivers; streams GPS every 5 s |
| A-04 | Support agent | Cancels, refunds, reassigns (2 – 5 % of orders) |
| A-05 – A-09 | External systems | Payment processor, merchant POS, maps/traffic, push/SMS/e-mail gateways, identity verification |

**Inside the scope:** accounts and roles, catalog, discovery and search, cart and checkout, order state machine, payment orchestration (authorize / capture / refund), merchant transmission with rate limiting, dispatch and batching, route and ETA, real-time tracking, notification orchestration and the analytics event stream. **Outside:** card processing and settlement, merchants' POS systems, map data, delivery of push/SMS by the gateways, Dasher background checks and payouts, ML model training.

### 2.3 Functional requirements

| ID | Requirement (short form) | Main use cases |
|---|---|---|
| FR-01 | Register, authenticate and authorize every actor by role | UC-02, UC-05 |
| FR-02 | Discovery and search of open, in-range merchants with window and fee | UC-01 |
| FR-03 | Menu, price, availability and hours changes visible to consumers in ≤ 60 s | UC-01, UC-04 |
| FR-04 | Checkout re-validates items, prices and merchant status; unique order id; same idempotency key ⇒ same order | UC-02 |
| FR-05 | Order state machine CREATED → … → DELIVERED (+ CANCELLED, DELIVERY FAILED) with immutable history and cancellation policy | UC-02, UC-03, UC-07, UC-09 |
| FR-06 | Transmit each paid order to its merchant without exceeding rate limits, without duplicates; cancel after 5 min without answer | UC-03 |
| FR-07 | Authorize at checkout, capture after delivery, void/refund by policy, Dasher earnings; each monetary operation at most once | UC-02, UC-07, UC-09 |
| FR-08 | Dasher state machine; OFFLINE after 2 min without heartbeat | UC-05 – UC-07 |
| FR-09 | Assign each confirmed order to a Dasher, batching up to two; re-dispatch offers not accepted in 45 s | UC-06 |
| FR-10 | Delivery window at checkout; recompute ETA and route on material changes | UC-02, UC-06 – UC-08 |
| FR-11 | Ingest location every 5 s; live position and ETA refreshed ≤ 5 s | UC-05, UC-08 |
| FR-12 | Notify consumer, merchant and Dasher of relevant state changes; push with SMS fallback; at most once per event | UC-07 – UC-10 |

### 2.4 Non-functional requirements

| ID | Requirement | Target |
|---|---|---|
| NFR-01 / 02 | Users | 8 M consumers, 700 k Dashers, 70 k merchants; 84 k average / **185 k peak concurrent** |
| NFR-03 / 04 | Throughput | **21.7 M req/h** average (≈ 6,000 req/s) · **51.6 M req/h** peak (≈ 14,300 req/s) |
| NFR-05 | Peak shape | 3-hour dinner peak; lunch at 60 %; 2× bursts for 15 min degrade gracefully |
| NFR-06 | Discovery and menu reads | p95 < 300 ms · p99 < 800 ms |
| NFR-07 | Checkout including payment authorization | **p95 < 1.5 s** · p99 < 3 s |
| NFR-08 | Order status read | p95 < 200 ms · p99 < 500 ms |
| NFR-09 | Location → map; event → notification | p95 < 5 s |
| NFR-10 | Dispatch decision | p95 < 60 s |
| NFR-11 | Availability of the core ordering path | **99.9 % per month (≤ 43.8 min)**; non-critical 99.5 % |
| NFR-12 | Durability and recovery | **RPO = 0** for orders and payments; recover from a data-center loss in **≤ 15 min** |
| NFR-13 | Consistency | Status converges in ≤ 5 s; **payments, order creation and assignment strongly consistent** |
| NFR-14 | Delivery SLA | ≥ 95 % on time; ETA ± 10 min for 90 % of orders |
| NFR-15 | Merchant integration | Respect each merchant's API rate limit 100 % of the time |
| NFR-16 / 17 | Data | ≈ 8.5 TB at launch; ≈ 54 TB/year (+23 %/year); orders 7 years, traces 90 days |
| NFR-18 / 19 | Geography and residency | US, Canada, Mexico, Colombia, Chile; RTT < 80 ms; local data-protection law (Colombia: Ley 1581/2012) |

### 2.5 Workload model

The design point is derived with Little's Law (50,000 concurrent orders ÷ 40-minute lifecycle = 75,000 orders/hour) and per-order request footprints, with every ratio traced to public DoorDash data in Delivery 1.

| Parameter | Average | Peak (dinner) | 20× growth (Delivery 3) |
|---|---:|---:|---:|
| Requests per hour | 21.7 M | 51.6 M | 434 M avg · 1.032 B peak |
| Requests per second | ≈ 6,028 | ≈ 14,333 | 120,556 avg · 286,667 peak |
| New orders per hour | 26,000 | 75,000 | 1.5 M (peak) |
| Concurrent orders in flight | 17,400 | 50,000 | 1.0 M |
| GPS reports per hour | 16.3 M | 36 M | 720 M |
| Read / write ratio | 90/10 transactional · 27/73 with telemetry | | |
| Data | 8.5 TB at launch · 54 TB/year | | 170 TB · ≈ 1.08 PB/year |
| Traffic by Region | us-east-1 45 % · us-west-2 30 % · ca-central-1 10 % · sa-east-1 15 % | | |

## 3. Final Software Architecture

The software architecture is cloud-independent by construction (Delivery 2) and was revised with the implementation lessons of Delivery 4. Orange elements in Figure 2 changed in Delivery 4.

![Figure 2. Final software architecture — 15 services, synchronous calls on paths where a human waits, durable events everywhere else](../../diagrams/final_service_architecture.svg)

### 3.1 Design principles

1. **Bounded contexts, one owner per datum** — no shared tables; other services use APIs or events (ADR-01, ADR-04).
2. **The order is a state machine with a single writer** — only S-06 changes an order's state; others emit facts (FR-05).
3. **Event-driven by default, synchronous by exception** — synchronous depth ≤ 2 hops, only where an actor waits (ADR-02).
4. **Sagas instead of distributed transactions**, every event through a **transactional outbox** (ADR-03, ADR-05, ADR-13).
5. **Separate the telemetry hot path** from the ACID path (ADR-07).
6. **CQRS read models** for discovery and tracking (ADR-06).
7. **Protect external dependencies** — per-merchant queues and token buckets; synchronous authorize, asynchronous capture (ADR-08, ADR-09).
8. **Retries are safe everywhere** — end-to-end idempotency keys and deterministic identifiers (ADR-12, added in Delivery 4).
9. **Fail fast and explicitly** when a dependency is down; a dependency outage is not an instance failure (ADR-14, ADR-16, added in Delivery 4).

### 3.2 Final service catalog

<div class="wide-notes">

| Service | Responsibility | Owned data | Sync in / out | Main events | Scaling driver (peak load) | Final notes |
|---|---|---|---|---|---|---|
| **S-01** API Gateway | Edge routing, token check, rate limiting | Configuration | C1 in; C2 out | — | Requests (14,300 req/s) | Never retries non-idempotent calls; requires `Idempotency-Key` on checkout, cancel, refund; maps dependency outages to 503 + `Retry-After` |
| **S-02** Real-time Gateway | WebSocket push, presence | Ephemeral registry | C11 in | — | Connections (145,000) | Clients reconnect anywhere; 10 s polling fallback |
| **S-03** Identity & Account | Accounts, roles, platform JWT | Relational | C2 in | `account.events` | Requests (125 req/s) | Cognito as IdP |
| **S-04** Merchant Catalog | Stores, menus, prices, availability | Relational + images + cache | C3, C10 in | `catalog.events` | Menu reads (1,100 req/s) | Read cache; ≤ 60 s visibility |
| **S-05** Search & Discovery | Geo + full-text ranking | Search index | C2 in; C6 out | consumes catalog | Queries (1,040 req/s) | CQRS read model |
| **S-06** Order | Cart, checkout, state machine, saga orchestrator | Relational: order, items, history, **idempotency keys, outbox, processed events** | C2 in; C3, C4, C5 out | `order.events` | Ops (520/s) | Order id = `uuid5(key)`; DB check **before** authorize; fail-fast 503 with circuit breaker; immediate publish + scheduled relay; idempotent, out-of-order-safe consumer |
| **S-07** Payment | Authorize, capture, void, refund, earnings ledger | Relational double-entry ledger | C5 in; processor out | `payment.events` | Requests (83 req/s) | Intent id derived from key; **orphan-authorization sweeper** (voids after 15 min without order) |
| **S-08** Merchant Integration | Rate-limited transmission to POS/tablet | Relational/KV transmission record + work queue | C10 out; POS out | `merchant.events` | Queue depth (208 msg/s) | Conditional put per order; re-emits stored outcome with the same event ids; partial batch failures; DLQ + redrive |
| **S-09** Dasher | Dasher state machine | KV with compare-and-set | C9 in | `dasher.events` | Requests (315 req/s) | Linearizable single-key writes |
| **S-10** Location | GPS ingestion, latest position | In-memory/KV latest + time series | C8 in | `location.updates` | Writes (10,000/s) | Latest-writer-wins; stale points dropped |
| **S-11** Dispatch | Assignment and batching per zone | KV assignment (CAS) + zone state | C7, C8, C9 out | `dispatch.events` | Orders in flight (50,000) | Conditional version check prevents double assignment during rebalance |
| **S-12** Route & ETA | Windows, ETAs, routes | Cache + road graph + ETA history | C4, C6, C7 in | `eta.events` | Computations (3,000/s) | Cached travel times when maps provider fails |
| **S-13** Tracking | Live delivery view | KV view by order | C11 out | consumes 4 topics | Reads (1,670 req/s) | **Read path that survives an order-database outage** |
| **S-14** Notification | Who/what/when/which channel | Templates + de-dup log | C11 out | consumes all | Queue depth (170 msg/s) | Off the critical path |
| **S-15** Analytics Ingestion | Operational event stream | Columnar store + archive | — | consumes all | Event rate (14,300/s) | Off the critical path |

</div>

All request-serving services are stateless; S-02 (connections) and S-11 (zone partitions) hold rebuildable in-memory state. All services expose `/live` (process only) and `/ready` (dependencies, informational).

### 3.3 Data architecture

| Store type | Services | Consistency | Transaction boundary |
|---|---|---|---|
| Relational (PostgreSQL) | S-03, S-04, S-06, S-07, S-08, S-14 | Strong within the service | ACID per aggregate (order + items + history + idempotency key + outbox row) |
| Key-value with conditional writes | S-09, S-11 | Linearizable per key | Single-key compare-and-set |
| In-memory KV / latest position | S-02, S-10, S-13 | Eventual (≤ 5 s) | None; idempotent by sequence |
| Search index | S-05 | Eventual from `catalog.events` | Idempotent upserts by version |
| Time series | S-10, S-12 | Append-only | None |
| Columnar + object storage | S-15, S-04 images, archives | Minutes behind events | None |

**Supporting tables made explicit by the prototype** (`prototype/src/order_service/schema.sql`): `idempotency_keys` (request hash, order id, stored response; inserted first so a concurrent duplicate blocks then replays; pruned after 7 days), `outbox` (unique `event_id`, partial index on unpublished rows, relayed with `FOR UPDATE SKIP LOCKED`), `processed_events` (idempotent consumer, 14 days) and `order_state_history` (every transition with its causing event).

**Event envelope.** `event_id = uuid5(aggregate, type, version)`, `event_type`, `aggregate_id`, `sequence`, `occurred_at`, `schema_version`, `producer`, `payload`. Deterministic identifiers make redelivery, relay republishing, DLQ redrive and S-08 re-emission harmless.

**Consistency guarantees.** *No double charge* is enforced at three layers — deterministic intent per key in S-07, unique idempotency key in S-06 and the orphan-authorization sweeper. *No order assigned to two Dashers* — conditional write on the assignment version in S-11 and `ReserveDasher` CAS in S-09. *No lost event* — outbox in the same transaction plus a relay with an alarm on its backlog. *Convergence ≤ 5 s* — events published within milliseconds of commit and applied by read models within seconds.

### 3.4 Communication architecture

**Synchronous (12 interactions).** C1 clients → S-01; C2 S-01 → domain services (≤ 10 ms overhead); on checkout only **C3 ValidateCart (50 ms), C4 QuoteWindow (100 ms) and C5 Authorize (1 s p95, 2 s timeout)**; dispatch uses C7 TravelTimeMatrix, C8 NearbyDashers, C9 ReserveDasher; C6 ZoneEstimates for the feed; C10 menu upserts from POS; C11 push through S-02; C12 external HTTPS calls. Every call has a timeout, a retry budget and a circuit breaker.

**Asynchronous (9 topics + 2 internal queues).** `order`, `payment`, `merchant`, `catalog`, `dasher`, `location`, `dispatch`, `eta` and `account` events, partitioned by aggregate id and retained ≥ 7 days for replay; Q1 per-merchant work queue (S-08) and Q2 per-channel send queue (S-14). Delivery is **at-least-once and may be out of order** even on ordered transports (relay republishing, DLQ redrive), so consumers are **idempotent and state-machine safe**: apply a transition only from an allowed state, ignore stale ones, accept implied intermediate states.

**Place-order saga.** Create order (S-06) → authorize (S-07, synchronous) → transmit to merchant (S-08) → merchant confirms → dispatch (S-11). Compensations: decline ⇒ no order; merchant rejects or 5 minutes pass ⇒ void authorization, cancel, release Dasher, notify.

**Client ↔ platform retry contract (Delivery 4).** Retries only with the same `Idempotency-Key`; exponential backoff 0.5 – 8 s with jitter; honour `Retry-After`; give up after 4 minutes with *"you have not been charged"*.

![Figure 3. Place-order saga with compensations (Delivery 2)](../../../delivery_2/diagrams/place_order_saga.svg)

## 4. Architecture Decision Register

ADR-01 – ADR-10 were taken in Delivery 2 and remain valid; ADR-11 – ADR-18 were taken while implementing the prototype and analysing failures. Full text: Delivery 2 §6 and Delivery 4 §5.4.

| ADR | Decision | Main alternative rejected | Requirement driven | Origin |
|---|---|---|---|---|
| 01 | Microservices decomposed by bounded context (15 services) | Modular monolith | NFR-03/04, NFR-11 | D2 |
| 02 | Event-driven backbone for the order lifecycle | Synchronous fan-out to 7 consumers | NFR-07, NFR-11 | D2 |
| 03 | Orchestrated saga (S-06) for place/cancel order | Choreography; 2PC | FR-05, NFR-12 | D2 |
| 04 | Relational stores for orders/payments; KV and time-series for logistics | One database for all | NFR-13, NFR-17 | D2 |
| 05 | Transactional outbox for event publication | Dual write | NFR-12 | D2 |
| 06 | CQRS read models for discovery and tracking | Read from write stores | NFR-06, NFR-08 | D2 |
| 07 | Dedicated Location service with in-memory latest positions | Positions in the order store | NFR-04, NFR-09 | D2 |
| 08 | Synchronous authorization, asynchronous capture and refund | All synchronous / all asynchronous | NFR-07, FR-07 | D2 |
| 09 | Per-merchant queues with token-bucket rate limiting | Direct POS calls from checkout | FR-06, NFR-15 | D2 |
| 10 | Server push over persistent connections, polling fallback | Polling only | FR-11, NFR-09 | D2 |
| 11 | Validate with a serverless slice (Lambda + Terraform) built for AWS Academy; production stays on Fargate. *Amended:* evidence campaign executed on the Floci emulator with the same Terraform | Fargate + ALB slice; CDK; Learner Lab run only | Delivery 4 constraints; repeatable, no-cost runs of the deployed artefacts | D4, final |
| 12 | Mandatory idempotency keys and deterministic ids on money-moving commands | Server-generated ids + best-effort dedup | FR-04, NFR-13 | D4 |
| 13 | Outbox with immediate publish + scheduled relay (`SKIP LOCKED`) | Relay only; CDC | NFR-12, NFR-07 | D4 |
| 14 | Fail fast (503 + `Retry-After`, circuit breaker) on DB unavailability; client retries with the same key | Queue checkout writes; hold requests | NFR-12, NFR-11 | D4 |
| 15 | AZ-balanced static stability for core services (≤ 90 % after losing one AZ) | Rely on auto scaling; global 50 % target | NFR-11, NFR-07 | D4 |
| 16 | Separate liveness from readiness; circuit breakers for dependencies | Dependency-aware health checks | NFR-11 | D4 |
| 17 | RDS Proxy on all six clusters; Aurora deferred | Direct connections; Aurora now | NFR-11, NFR-12 | D4 |
| 18 | Partial batch failures, DLQ and redrive for every queue consumer | Whole-batch retry; catch-and-drop | NFR-12, FR-06 | D4 |

## 5. Final Cloud Architecture

### 5.1 Global deployment

![Figure 4. Final global deployment — four active, independent regional cells; only asynchronous replication crosses Regions](../../diagrams/final_global_architecture.svg)

The platform runs **active-active in four Regions** sized by traffic share: `us-east-1` (45 %), `us-west-2` (30 %), `ca-central-1` (10 %, Canadian residency) and `sa-east-1` (15 %, Latin America, Ley 1581/2012). Route 53 routes by latency and health; CloudFront and AWS WAF protect the edge; Cognito provides identity. **No request path makes a synchronous cross-Region call**; S3 archives, AWS Backup copies and Redshift analytics replicate asynchronously. Losing a whole Region is handled by Route 53 health checks with RTO ≤ 15 min (NFR-12).

### 5.2 Regional cell

![Figure 5. Final regional cell (three AZs) — Delivery 4 changes in orange](../../../delivery_4/diagrams/regional_cell_v2.svg)

The full component diagram with official AWS icons is Figure 1 of Delivery 3 (`delivery_3/diagrams/aws_architecture.svg`); Figure 5 shows the final resilience-relevant topology of one cell.

### 5.3 Service → AWS mapping and final compute sizing

Sizing: Delivery 3 used `N = max(floor, ⌈load ÷ (capacity × 0.7)⌉)` per Region; the final design (ADR-15) sizes every core service with `k` tasks in **each** of the three AZs, `k = max(1, ⌈regional load ÷ (2 × capacity × 0.9)⌉)`, so the loss of one AZ leaves ≤ 90 % utilisation without any control-plane action. Model: `delivery_4/cost/final_model.py`.

| ID | AWS execution | Data and integration | Task vCPU/GB | Avg | Peak | 20× avg | 20× peak | ρ after AZ loss (peak) |
|---|---|---|---|---:|---:|---:|---:|---:|
| S-01 | API Gateway + ALB + Fargate | WAF, X-Ray | 1 / 2 | 12 | 18 | 111 | 240 | 0.806 |
| S-02 | NLB + Fargate (WebSocket) | DynamoDB registry, ElastiCache | 2 / 4 | 12 | 24 | 200 | 417 | 1.087 (non-core) |
| S-03 | Fargate | Cognito, RDS PostgreSQL | 0.5 / 1 | 12 | 12 | 12 | 21 | 0.094 |
| S-04 | Fargate | RDS, ElastiCache, S3 images | 0.5 / 1 | 12 | 12 | 30 | 78 | 0.495 |
| S-05 | Fargate | OpenSearch (3 nodes), ElastiCache | 1 / 2 | 12 | 15 | 78 | 177 | 0.78 |
| S-06 | Fargate | RDS Multi-AZ + Proxy, MSK, EventBridge | 1 / 2 | 12 | 12 | 54 | 120 | 0.78 |
| S-07 | Fargate | RDS ledger + Proxy, Secrets Manager | 0.5 / 1 | 12 | 12 | 21 | 51 | 0.311 |
| S-08 | Fargate workers | SQS per merchant + DLQ | 0.5 / 1 | 12 | 12 | 30 | 75 | 0.468 |
| S-09 | Fargate | DynamoDB (CAS) | 0.5 / 1 | 12 | 12 | 21 | 42 | 0.236 |
| S-10 | Fargate | DynamoDB latest, Timestream | 1 / 2 | 12 | 12 | 72 | 138 | 0.90 |
| S-11 | Fargate (zone partitions) | DynamoDB, ElastiCache, EventBridge | 2 / 4 | 12 | 21 | 120 | 339 | 0.75 |
| S-12 | Fargate | ElastiCache, S3 road graph | 2 / 4 | 12 | 21 | 111 | 339 | 0.75 |
| S-13 | Fargate | DynamoDB tracking view | 1 / 2 | 12 | 12 | 42 | 117 | 0.751 |
| S-14 | Fargate workers | SQS per channel, SNS | 0.5 / 1 | 4 | 5 | 18 | 50 | queue absorbs |
| S-15 | Fargate workers | MSK, S3 Parquet, Redshift Serverless | 1 / 2 | 4 | 10 | 40 | 138 | lag, no loss |
| | **Total** | | | **164** | **210** | **960** | **2,342** | |

![Figure 6. Utilisation of the surviving tasks after losing one AZ at peak, Delivery 3 sizing versus final sizing](../../diagrams/chart_az_loss_utilisation.svg)

**Auto scaling.** Target tracking on the service's own driver (requests per target, queue depth, connections, consumer lag) at 70 %; scale-out evaluated over 3 min, scale-in over 10 min; core services scale in steps of 3 tasks (one per AZ) with ECS AZ rebalancing enabled.

### 5.4 Networking

| Element | Final configuration |
|---|---|
| VPC per Region | `10.10/16` (us-east-1), `10.20/16`, `10.30/16`, `10.40/16`; non-overlapping for future peering |
| Subnets (3 AZs) | Public `x.1-3.0/24` (ALB, NLB, NAT) · private app `x.11-13.0/24` (ECS) · private data `x.21-23.0/24` (RDS, cache, brokers) |
| Egress | One NAT Gateway per AZ (12 in total) for external APIs; gateway/interface endpoints for S3, ECR, CloudWatch, SQS, SNS, EventBridge, Secrets Manager, STS in all three AZs |
| Load balancing | Public ALB `:443` and NLB (WebSocket) per Region, cross-zone on; health check on **`/live` every 5 s, 2 failures ⇒ 10 s detection** (was 10 s × 2) |
| Security groups | Edge → app on service ports; app → data on DB/cache/broker ports only; data has no other ingress; NACLs as coarse stateless guards; VPC flow logs 90 days |
| AZ evacuation | Application Recovery Controller **zonal shift** runbook for gray failures |

### 5.5 Data infrastructure

| Store | AWS service and configuration | RPO / RTO |
|---|---|---|
| Relational (6 clusters per Region) | RDS PostgreSQL `db.m6g.large` Multi-AZ, PITR 35 d, KMS; **RDS Proxy on all six**; read replicas for Order and Catalog; failover events → SNS | RPO 0; ≈ 40 s client-perceived failover (est.) |
| Key-value | DynamoDB on-demand, conditional writes, streams, PITR | RPO 0 (regional) |
| Cache | ElastiCache Redis `cache.r6g.large`, Multi-AZ automatic failover | ≈ 1 s (cache only, rebuildable) |
| Search | OpenSearch `m6g.large.search`, **3 data nodes, zone awareness 3** | 0 for acknowledged writes; rebuildable |
| Time series | Timestream, 90-day retention | 0 (regional) |
| Objects and archive | S3 Standard → IA 30 d → Glacier 90/365 d, versioning, cross-Region replication | 0 |
| Analytics | Redshift Serverless (1 RPU → 8 RPU at 20×) | minutes behind |
| Backups | AWS Backup daily + cross-Region copy; **restore drill in the runbook** | regional DR RTO ≤ 15 min |

**20× growth.** Compute scales by adding tasks; four components do not and are handled explicitly: RDS single-writer primaries (shard by `order_id` / `intent_id`: 24 → 96 clusters), connection limits (RDS Proxy), DynamoDB hot keys (partition-key salting for zone state) and broker/network quotas (MSK partitions ×20, quota increases, VPC endpoints).

### 5.6 Messaging

| Need | AWS service | Configuration |
|---|---|---|
| Domain event backbone (E1 – E9) | Amazon MSK | RF = 3, `min.insync.replicas = 2`, `acks=all`, unclean leader election off, 7-day retention, partitions by aggregate id |
| Work queues (Q1, Q2) and worker triggers | Amazon SQS | DLQ after 5 receives, alarm on the first DLQ message, `start-message-move-task` redrive, partial batch failures |
| Fan-out | Amazon SNS | Notification channels, alarm topics |
| Timers (saga deadlines, 45 s offers, dispatch cycles, outbox relay) | EventBridge Scheduler | Replace in-process timers |

### 5.7 Operations and observability

- **Logs:** structured JSON per service, correlation ids (`order_id`, `dasher_id`, `trace_id`), 30 days (audit 90 days, CloudTrail 1 year).
- **Metrics and alarms:** latency p95/p99 vs NFR targets, 5xx rate, saturation, queue depth and age, consumer lag, RDS CPU/connections/replica lag, `order_status_lag_seconds` (NFR-13), `OutboxPending` and `OutboxOldestAgeSeconds` (ADR-13), `DbUnavailable` (ADR-14), DLQ not empty (ADR-18), on-time rate (NFR-14).
- **Detection of silent failures:** CloudWatch Synthetics checkout canary, 1 run/min per Region; RDS event subscriptions.
- **Tracing:** X-Ray at 5 % (100 % with `x-debug`), `trace_id` propagated in HTTP and event headers.
- **Deployments:** ECS rolling updates (maximum 200 %, new tasks must pass `/live` before old ones drain), S-02 connection draining; CI on GitHub Actions (tests + `terraform validate`).

### 5.8 Security

| Concern | Control |
|---|---|
| Identity and authorization | Cognito user pools → S-03 platform JWT (`sub`, `roles`, `region`, `exp`) → Lambda authorizer with cached JWKS at API Gateway; channel authorization on WebSocket upgrade |
| Least privilege | One IAM role per ECS task definition scoped to the exact tables, queues, buckets and secrets the service owns (prototype: `LabRole`, a lab constraint) |
| Secrets | Secrets Manager with 30-day rotation; Parameter Store for non-secret flags |
| Encryption | KMS customer-managed keys at rest (RDS, DynamoDB, ElastiCache, MSK, S3, logs, secrets); TLS 1.2+ in transit, including internal HTTP/2 |
| Network | Private app and data tiers; WAF rate limits and managed rules; VPC endpoints; GuardDuty on flow logs |
| Audit and compliance | CloudTrail, AWS Config rules (encryption, public access); card data tokenized by the processor (never enters the platform); Colombian personal data processed in `sa-east-1` (Ley 1581/2012) |

## 6. Prototype — Vertical Slice (AWS Academy design, executed on Floci)

### 6.1 Scope and flow

The slice implements **order placement** (UC-02), the workflow that carries money (FR-07), the strictest consistency rules (NFR-13), RPO = 0 (NFR-12) and the checkout latency target (NFR-07), and that starts the saga every other domain depends on.

![Figure 7. Vertical slice — AWS services as provisioned by Terraform; executed on the Floci emulator (numbers follow one order)](../../../delivery_4/diagrams/prototype_slice.svg)

| Step | Component | What it validates |
|---|---|---|
| 1 | Client → API Gateway HTTP API, `POST /v1/orders` with `Idempotency-Key` | Edge, throttling (100 rps / burst 200) |
| 2 | Lambda `order-api` (S-06), in VPC across 2 AZs | Stateless service compute |
| 3 | One PostgreSQL transaction: idempotency key + order + items + history + outbox | ADR-04, ADR-05, ADR-12 |
| 4 | Publish `OrderCreated` to SQS through a VPC endpoint (terminal events to the `order-events` queue, F9); EventBridge relay every minute | ADR-13 |
| 5 – 6 | Lambda `merchant-worker` (S-08) records the transmission in DynamoDB with a conditional write | ADR-09, ADR-18, idempotent consumer |
| 7 – 9 | Worker answers on the inbox queue; Lambda `order-events` moves the order to `CONFIRMED` or `CANCELLED` (+ payment void) | ADR-03 saga and compensation, FR-05 |
| 10 | `GET /v1/orders/{id}` returns the order and its full history | NFR-08 |

Collaborators outside the slice keep their contracts as deterministic stubs inside S-06: C3 ValidateCart, C4 QuoteWindow and C5 Authorize (120 ms simulated latency; token `tok_decline` declines).

### 6.2 AWS resources (Terraform)

| Layer | Resources and configuration |
|---|---|
| Network | VPC `10.10.0.0/16`, private app subnets `10.10.11-12.0/24` and data subnets `10.10.21-22.0/24` in 2 AZs; no IGW, no NAT; SQS interface endpoint; 3 security groups |
| Compute | 5 Lambda functions (Python 3.12): `order-api` (512 MB, 10 s), `order-events`, `outbox-relay`, `order-admin` in the VPC; `merchant-worker` outside the VPC (batch 5, max concurrency 5) |
| Data | RDS PostgreSQL 16 `db.t3.micro`, 20 GB, encrypted, private, TLS, `db_multi_az` variable; DynamoDB `merchant-transmissions` on-demand, PITR, TTL 7 d |
| Messaging | SQS `merchant-orders` and `order-inbox`, each with a DLQ (`maxReceiveCount` 5), SSE, long polling, 14-day retention; SQS `order-events` (stand-in for the `order.events` topic, F9); EventBridge `rate(1 minute)` |
| Edge | API Gateway HTTP API, 3 routes, throttling, detailed metrics |
| Observability | 14 CloudWatch alarms → SNS, dashboard, JSON logs, EMF metrics (`DbUnavailable`, `OutboxPending`, …), log-metric filter on `database_unavailable` (F11) |
| Scripts | `setup.sh` (installs Terraform in CloudShell, applies, migrates; *Floci mode* when `AWS_ENDPOINT_URL` is set), `teardown.sh`, `run_all.sh` (AWS: setup → demo → load test → drills → evidence zip → teardown), `floci/run_floci.sh` (same campaign on the emulator) |

Running cost while deployed ≈ **$0.04 – $0.05 per hour** in AWS; zero on Floci.

### 6.3 API contract

| Request | Responses |
|---|---|
| `POST /v1/orders` + `Idempotency-Key` | 201 created · 201 + `idempotent-replay: true` · 400 validation · 402 declined (no order) · 409 key reused with another body · 503 + `retry-after: 5` (nothing created) · 429 throttled |
| `GET /v1/orders/{orderId}` | 200 with items and state history · 404 · 503 |
| `GET /health` · `GET /health?deep=true` | liveness · readiness with a database round trip |

### 6.4 Implementation decisions

| Decision | Reason |
|---|---|
| Lambda for the slice, Fargate in production (ADR-11) | Learner Lab limits (no role creation, short sessions, budget); the code is runtime-agnostic |
| Terraform + `setup.sh` instead of CDK | `LabRole` only — CDK bootstrap needs to create roles |
| SQS inbox instead of MSK for `merchant.events` | Same at-least-once, out-of-order semantics; MSK outside the lab budget |
| Database check before `Authorize` | Avoids authorization holds for orders that cannot be committed (finding F2) |
| Credentials in an encrypted Lambda environment variable | Lab simplification; production keeps Secrets Manager with rotation |
| Single-AZ `db.t3.micro` by default | Learner Lab RDS restrictions; the drills document the Multi-AZ difference |
| Evidence campaign on Floci, same Terraform (`aws_endpoint`, `db_ssl` variables) — ADR-11 amendment | Runs the deployed artefacts (Lambda containers, PostgreSQL 16, SQS mappings, DLQs, schedule, alarms) repeatably and at no cost; physical AZs, Multi-AZ failover, RDS Proxy and AWS latencies stay model estimates |

## 7. Prototype Evidence

### 7.1 Verification independent of the lab

`prototype/tests/test_vertical_slice.py` runs the real handlers against **PostgreSQL 16** with SQS and DynamoDB emulated by *moto*, locally and in GitHub Actions together with `terraform validate`. Last run (2026-12-03, after the F9 routing change): **10 passed** (Appendix A.1).

| Test | Property verified |
|---|---|
| `test_checkout_creates_order_and_publishes_event` | 201, totals, `OrderCreated` on the queue, outbox drained |
| `test_idempotent_replay_and_conflict` | Same key ⇒ same order and replay header; other body ⇒ 409; one order only |
| `test_validation_and_decline` | 400 without key / empty cart; 402 on decline and **no order without authorization** |
| `test_crash_after_commit_is_recovered_by_retry_and_relay` | Crash between commit and reply: retry replays, relay publishes, **0 duplicate payment intents** |
| `test_full_async_flow_confirmed_and_duplicates` | Worker → inbox → `CONFIRMED`; events **duplicated and reversed** still give the correct history |
| `test_merchant_rejection_cancels_order` | Compensation: `CANCELLED` + `OrderCancelled` with `payment_action = VOID`, routed to `order-events` (F9) |
| `test_worker_failure_reports_partial_batch` | Only the failed message returns to SQS |
| `test_database_unavailable_returns_503_and_batch_failures` | 503 + `Retry-After`; liveness stays 200; consumers and relay fail softly |
| `test_health`, `test_admin_verify` | Health endpoints; verification tooling used by the drills |

A local emulation of the whole slice with PostgreSQL stopped for 30 s recovered **61 of 61** rejected checkouts with their original keys and left **0 duplicate payment intents** (Appendix A.3).

### 7.2 Evidence from the deployed slice (Floci emulation run)

The slice was deployed with its unchanged Terraform on **Floci 2.6.0** [19] and exercised with the scripts written for the Learner Lab (`prototype/floci/run_floci.sh`): every Lambda function ran as its own container, the RDS instance as a PostgreSQL 16 container with persistent storage, and API Gateway v2, SQS (mappings, visibility, DLQs, redrive), DynamoDB, the EventBridge schedule, CloudWatch Logs and alarms were emulated. The campaign ran **twice** on 3 December 2026: first in a Linux sandbox (locally built images, TLS on; the source of F9, archived in `delivery_4/evidence/floci/run1_linux/`), then on a **Windows 11 laptop with Docker Desktop**, stock images and Terraform 1.17, with F9 and F11 in the code. The evidence below is from the second run; it also exposed two Windows portability defects in the evidence scripts (Git Bash path rewriting, a > 32 KB command line), which were fixed, and because of the second one Scenarios B and C were executed twice.

| Aspect | On Floci | Use in this report |
|---|---|---|
| Business flow (idempotency, outbox, saga) | Same code, real containers, real PostgreSQL | **Evidence** |
| Lambda faults, SQS redrive | Enforced | **Evidence** (Scenario A) |
| SQS → Lambda pollers | 1 poller, 1 batch/s (AWS starts 5 and scales) | Async completion under a burst is not an AWS latency |
| Network | Loopback; no physical AZs or security-group filtering | Latency is a lower bound; Scenario B evacuation is control-plane only; Scenario C partition = `docker pause` of the database container |
| CloudWatch | Alarms evaluated; metric data only for SQS and log-metric filters | Queue and log-based alarms fired; others stay `OK` (F11) |
| RDS | Reboot = container recreated on the same storage; no Multi-AZ, no Proxy | Failover durations stay model estimates [5], [6] |

**Results.** *End to end:* every contract of §6.3 behaved as designed (201, replay, 409, 402 without order, 503 path), and the saga reached `CONFIRMED` in 7.2 s and `CANCELLED` + `VOID` in 3.7 s. *Load:* 300 checkouts at concurrency 8 — **0 errors**, p50 178 ms / p95 248 ms; the p99 of 4.57 s is cold starts (new execution environments when concurrency rose; without them p95 = 221 ms); async completion p95 48 s because the emulator drains the queue at 5 messages/s (F10; 57 s in the first run, before F9). *Integrity:* 0 duplicate payment intents and an empty outbox after every run.

<!-- INCLUDE ../../../delivery_4/evidence/floci/01_end_to_end.md -->

<!-- INCLUDE ../../../delivery_4/evidence/floci/02_load_test.md -->

## 8. Resilience Analysis

Each scenario is analysed for the **production architecture at peak load** (the worst case) and exercised on the prototype with a drill script. Shared facts: at peak, us-east-1 carries `75,000 × 0.45 ÷ 3,600 ≈ 9.4` checkouts/s; RDS Multi-AZ failover typically takes **60 – 120 s** [5]; RDS Proxy routes directly to the new primary and AWS states it reduces failover time by **up to 66 %** [6], i.e. ≈ 40 s. Times are measured from the failure, *t₀*.

### 8.1 Scenario A — one application instance fails

| Dimension | Analysis |
|---|---|
| **Detection** | ALB health check on `/live` every 5 s, unhealthy threshold 2 ⇒ **≤ 10 s**; ECS container health check flags it in ≤ 30 s; alarms on `UnHealthyHostCount` and 5xx; Synthetics canary ≤ 1 min. |
| **Failover** | Automatic: the ALB stops routing to the target after ≤ 10 s. During the window the target held 1/3 of us-east-1 checkouts (3 S-06 tasks, one per AZ): `9.4 ÷ 3 × 10 s ≈ 31` requests fail on the target timeout. |
| **Recovery** | ECS replaces the task (launch + image pull + 2 healthy checks) ⇒ full capacity in **≈ 1.5 – 2 min**; survivors run at **ρ = 0.78** meanwhile (Delivery 3 sizing: up to 1.075, saturated). Prototype: Lambda discards the environment; the next invocation cold-starts (≈ 1 – 2 s). |
| **Data loss** | **None.** Uncommitted transactions roll back; committed ones are returned by the idempotent retry and published by the relay within ≤ 60 s; messages held by a dead worker reappear after the 30 s visibility timeout. |
| **User impact** | ≈ 31 checkouts see 502/504 once and succeed on retry (+1 – 3 s), no duplicate charge; others see p95 ≈ 1.48 s for ≈ 2 min. |
| **Prototype drill** | `chaos/scenario_a.sh`: A1 crash-after-commit (30 %) and hang (10 %) in `order-api` while the probe places 2 orders/s; A2 poison worker ⇒ 5 receives ⇒ DLQ ⇒ fix ⇒ redrive; A3 worker concurrency 0 ⇒ backlog ⇒ drain. |
| **Result on Floci** | A1: 240 checkouts; the 78 s failure window gave 22 × 500 and 3 client timeouts — **25 / 25 recovered** with the same key, 240 / 240 orders present once, 0 duplicate intents, outbox empty. A2: 5 receives per message, all 10 in the DLQ after ≈ 130 s; the redrive emptied it in ≤ 20 s (the DLQ alarm, 60 s period, went to `ALARM` in the first run and stayed `OK` in the second, where the DLQ was non-empty for only ≈ 10 s). A3: backlog of 30 drained 55 s after concurrency was restored. |

<!-- INCLUDE ../../../delivery_4/evidence/floci/03_scenario_a.md -->

### 8.2 Scenario B — one Availability Zone becomes unavailable

| Dimension | Analysis |
|---|---|
| **Detection** | ALB/NLB health checks fail for every target in the AZ in ≤ 10 s and its node IP leaves DNS (60 s TTL); RDS detects loss of the primary and fails over automatically; MSK re-elects leaders; per-AZ `UnHealthyHostCount`, RDS failover events, canary. Route 53 keeps the Region in service (two AZs healthy). |
| **Failover** | *Automatic:* ALB stops routing (≤ 10 s); RDS promotes the synchronous standby (≈ 40 s with Proxy, ≤ 120 s without); ElastiCache promotes its replica; MSK continues with RF 3 / ISR 2; DynamoDB, SQS, SNS, S3, Timestream are regional and unaffected; ECS relaunches tasks in surviving AZs (1 – 5 min). *Manual (decision only):* zonal shift for gray failures. |
| **Recovery** | When the AZ returns: RDS rebuilds the standby there (no failback), ECS AZ rebalancing, OpenSearch reallocates replicas, Redis re-adds a replica. **Split-brain:** one RDS writer endpoint (Proxy follows it); unclean leader election disabled in MSK; Dispatch assignments use conditional version checks; a former Redis primary returns as replica (cache only). |
| **Data loss (RPO)** | RDS Multi-AZ **0**; DynamoDB, S3, SQS, Timestream **0**; MSK **0** with `acks=all`; OpenSearch 0 for acknowledged writes; ElastiCache ≈ 1 s (cache and latest positions, rebuilt within one 5 s cycle); WebSocket connections in the AZ reconnect. |
| **User impact** | In one Region (≈ 45 % of users at most): writes to clusters whose primary was in the AZ pause ≈ 40 s and are retried automatically; one third of in-flight requests fail once; capacity runs at **ρ ≤ 0.806**, checkout p95 ≈ **1.54 s** for ≈ 5 min; tracking falls back to polling for affected clients. Delivery 3 sizing: seven core services at ρ 1.002 – 1.20 until scale-out. |
| **Prototype drill** | `chaos/scenario_b.sh` reproduces the effects in the lab (an AZ cannot be taken offline): moves every in-VPC function to the surviving AZ's subnet while the probe runs, fails the database out of the AZ (forced failover if Multi-AZ, reboot otherwise) and rebalances. With the lab's Single-AZ database it shows the gap production closes with Multi-AZ. |
| **Result on Floci** | 839 checkouts: the subnet evacuation caused no errors (control-plane only on the emulator); the reboot recreated the database container on the same storage — **4 × 503 in 2.0 s, 4 / 4 recovered**, 839 / 839 orders present, 0 duplicates. The behaviour is the evidence; the durations of a real Multi-AZ failover or Single-AZ restore remain the AWS figures used in §8.5. |

<!-- INCLUDE ../../../delivery_4/evidence/floci/04_scenario_b.md -->

### 8.3 Scenario C — the database is unavailable for 2 – 5 minutes

| Dimension | Analysis |
|---|---|
| **Detection** | Per request: connection timeout of **3 s** or SQLSTATE `57P01`, mapped to `DatabaseUnavailable`; circuit breaker opens after 5 failures in 10 s (requests then fail in milliseconds; half-open probe every 5 s); `DbUnavailable` alarm at 1/min, RDS events, 5xx alarm, canary. Health checks deliberately do **not** include the database (ADR-16). |
| **Failover** | Multi-AZ promotes the standby in 60 – 120 s; RDS Proxy keeps client connections ⇒ ≈ 40 s perceived. In-flight transactions roll back (no acknowledged commit is lost); in-flight requests return 503. A network partition or maintenance window cannot be shortened by failover: writes stay unavailable for its duration. |
| **Recovery** | Automatic: the data layer reconnects on the next request (`db.reset()` in the prototype; pool validation + Proxy in production); inbox consumers returned messages as batch failures and SQS redelivers them after 60 s; the relay publishes rows committed just before the outage within ≤ 60 s; clients retry with the same key. |
| **Data loss** | **RPO = 0.** Writes during the outage are **rejected with 503 — never queued or silently dropped**; events waiting for the database stay in SQS (14 days) or MSK (7 days). |
| **User impact** | *Fails:* placing and cancelling orders (503 `ORDER_STORE_UNAVAILABLE`; the app retries up to 4 min, then shows "you have not been charged"). *Keeps working:* browsing and search, live tracking and status (S-13 view), Dasher flows and dispatch, queued notifications, order history from the read replica. At peak in us-east-1 a 5-min outage delays ≈ 2,800 checkout attempts; a 40 s failover ≈ 380 — none lost. |
| **Prototype drill** | `chaos/scenario_c.sh [--hold 180]`: probe at 2 orders/s; reboot the instance (forced failover when Multi-AZ) and optionally revoke the PostgreSQL ingress rule for the hold time (security groups are stateful, so the reboot is what drops established connections); then retry every rejected order with its original key and verify each acknowledged order exists exactly once. On Floci the partition is reproduced by `docker pause` of the database container (security groups are not enforced there). |
| **Result on Floci** (reboot + 180 s partition) | 1,020 checkouts: **347 × 503** (all with `Retry-After`) in a **178.2 s** window — the outage itself — and **347 / 347 recovered** with the same key (max 2.8 s after the database returned); **1,020 / 1,020** orders present, **0** duplicate intents, outbox and inbox drained on their own; successful checkouts kept p95 198 ms. Detection: one `database_unavailable` log event per rejection; the metric alarms stayed `OK` because Floci publishes no Lambda/EMF metrics, while the log-metric-filter alarm added for F11 went to `ALARM` in every database drill (4 transitions). |

<!-- INCLUDE ../../../delivery_4/evidence/floci/05_scenario_c.md -->

State of the slice at the end of the second run (4,310 orders, 0 duplicate payment intents, 8,620 events published and processed, empty outbox and DLQs, alarm history):

<!-- INCLUDE ../../../delivery_4/evidence/floci/00_deployment.md -->

### 8.4 Architecture changes and their cost-effectiveness

| Scenario | Change | Cost (initial / 20×, $/month) | Effect | Verdict |
|---|---|---:|---|---|
| A | Health check 5 s × 2 on `/live` (ADR-16) | 0 | Halves the error window | Adopted |
| A, B | AZ-balanced static stability (ADR-15) | 1,523 / 6,814 | Removes saturation after task or AZ loss | Adopted |
| A | Synthetics canary + 40 alarms | 214 / 214 | Silent failures detected in ≤ 1 min | Adopted |
| B | Third OpenSearch node, zone awareness 3 | 374 / 374 | Search survives an AZ without manual action | Adopted |
| B, C | RDS Multi-AZ (kept from Delivery 3) | 3,084 / 49,336 | Only option meeting RPO 0 and 15-min recovery | Mandatory |
| B, C | RDS Proxy on all clusters (ADR-17) | 526 / 8,410 | Failover ≈ 120 s → ≈ 40 s; saves ≈ 8 min/month | Adopted — best ratio |
| C | Fail fast + idempotent retry + breaker (ADR-14) | 0 | Explicit, bounded, loss-free | Adopted |
| C | Aurora PostgreSQL | ≈ +20 % instance cost + migration | ≈ 2 – 3 min/month more | Deferred to the 20× sharding project |
| Region | Active-passive second database Region per cell | ≈ +100 % RDS | Already covered by four active cells | Rejected |

### 8.5 Error budget against the 99.9 % SLA

Expected monthly downtime of the ordering path in equivalent full-outage minutes (a regional event is weighted by its traffic share, 0.25 on average). Frequencies are stated team assumptions.

| Failure mode | Assumed frequency | Delivery 3 design | Final design |
|---|---|---:|---:|
| A — task failure on the checkout path | 10 per month in 2-task-floor Regions | 90 s at ρ > 1 × 0.30 × 10 ≈ **4.5 min** | 10 s × 1/3 × 0.30 × 10 ≈ **0.2 min** |
| B — AZ loss | 1 per Region per year | 15 min × 0.25 ÷ 3 ≈ **1.25 min** | 2 min × 0.25 ÷ 3 ≈ **0.17 min** |
| C — RDS failover | 2/month × 3 checkout clusters × 4 Regions = 24 | 24 × 120 s × 0.25 ≈ **12 min** | 24 × 40 s × 0.25 ≈ **4 min** |
| **Total** | | **≈ 17.8 min (41 %)** | **≈ 4.4 min (10 %)** |

![Figure 8. Error budget consumed by the three failure modes, Delivery 3 design versus final design](../../diagrams/chart_error_budget.svg)

With a Single-AZ database the model is dominated by instance replacement or point-in-time restore (tens of minutes per event) and exceeds the budget with one or two events per month — Multi-AZ is mandatory. The ≈ 39 minutes left are available for deployments, regional events (RTO ≤ 15 min) and unknown failure modes.

## 9. Final Quantitative Analysis

**Method.** Request rates from Delivery 1; task counts and utilisations from `final_model.py`, evaluated per service and per Region (Scenario A removes one task; Scenario B removes the busiest AZ, `⌈N/3⌉` tasks per Region and service). Checkout p95 = 1,000 ms for C5 *Authorize* (external, load-independent) + 200 ms for C2 + C3 + C4 and the S-06 transaction, inflated by queueing as `200 × (1 − ρ₀) ÷ (1 − ρ)` with ρ the highest utilisation on the checkout path (S-01, S-04, S-06, S-07, S-12) and ρ₀ = 0.475. Adding per-hop p95 values is conservative: the estimates are upper bounds.

| Scenario | Req/hour | Instance count (Fargate tasks) | Capacity during the window | Checkout-path max ρ | Est. p95 checkout | User impact |
|---|---:|---:|---|---:|---:|---|
| Normal load | 21.7 M | 164 | 100 % | 0.475 | **1,200 ms** | none |
| Peak load | 51.6 M | 210 | 100 % | 0.537 | **1,227 ms** | none |
| 20× growth, average | 434 M | 960 | 100 % | 0.594 | **1,258 ms** | none (with sharding, Proxy, quotas) |
| 20× growth, peak | 1.032 B | 2,342 | 100 % | 0.600 | **1,262 ms** | none |
| Instance failure (A) | 51.6 M | 209 of 210 for 1.5 – 2 min | 2/3 of S-06 in one Region | 0.780 | **1,477 ms** | ≈ 31 checkouts retried once; no loss |
| AZ failure (B) | 51.6 M | 134 of 210 for 1 – 5 min | 2/3 of every regional service; writes paused ≤ 40 s | 0.806 | **1,542 ms** | one Region: p95 above target ≈ 5 min |
| DB failure (C) | 51.6 M | 210 (compute unaffected) | 0 % checkout writes in one cluster for ≈ 40 s (failover) to 2 – 5 min (partition); reads 100 % | — | n/a — 503, then ≈ 40 – 50 s to success | ≈ 380 – 2,800 checkouts delayed; 0 lost |

Delivery 3 sizing, for comparison: 118 / 164 / 818 / 2,060 tasks; p95 1,326 / 1,296 / 1,350 / 1,347 ms; saturated (ρ 1.075 and 1.125) in Scenarios A and B. Measured on the prototype (Floci, behaviour rather than AWS performance): load 300 checkouts, 0 errors, p50 / p95 178 / 248 ms; Scenario A 25 / 25, B 4 / 4 and C 347 / 347 failed first attempts recovered with the same key; **0 lost and 0 duplicated orders in every run** (Section 7.2, Section 8).

## 10. Final Cost Breakdown

Method and unit prices as in Delivery 3 (us-east-1 on-demand, 730 h/month, accessed 2026-11-22), plus RDS Proxy **$0.015 per vCPU-hour** [7], OpenSearch `m6g.large.search` **$0.128/h** [8] and CloudWatch Synthetics **$0.0012 per run**, alarms **$0.10/month** [9] (accessed 2026-11-30). Files: `delivery_4/cost/cost_model_final.csv`, `resilience_cost_delta.csv`, `capacity_model_final.csv`, `scenario_analysis.csv` (`python delivery_4/cost/final_model.py` regenerates them).

### 10.1 Monthly cost

| Category | Initial — Delivery 3 | **Initial — final** | 20× — Delivery 3 | **20× — final** |
|---|---:|---:|---:|---:|
| Compute (ECS Fargate) | 4,872 | **6,395** | 49,740 | **56,554** |
| Databases (RDS, DynamoDB, Timestream, OpenSearch, Redshift) | 30,761 | **31,660** | 559,373 | **568,156** |
| Caching (ElastiCache) | 2,733 | 2,733 | 10,932 | 10,932 |
| Storage (S3) | 1,472 | 1,472 | 29,440 | 29,440 |
| Networking (data transfer, NAT, load balancers) | 761 | 761 | 5,224 | 5,224 |
| Messaging (SQS, SNS, EventBridge, MSK) | 8,707 | 8,707 | 144,710 | 144,710 |
| Monitoring (CloudWatch, X-Ray, Synthetics) | 12,018 | **12,232** | 240,356 | **240,570** |
| Security (WAF, Secrets Manager, KMS) | 3,477 | 3,477 | 66,058 | 66,058 |
| **Total ($/month)** | **64,801** | **67,437** | **1,105,834** | **1,121,644** |

*Correction:* the Delivery 4 report printed the final compute row as $6,341 / $54,988; the model and the totals use **$6,395 / $56,554** (= 4,872 + 1,523 and 49,740 + 6,814). The Delivery 4 source has been corrected in the final repository.

### 10.2 Cost of resilience

| Item | Initial | 20× | Formula |
|---|---:|---:|---|
| AZ-balanced static stability (ADR-15) | 1,523 | 6,814 | ΔFargate tasks × (vCPU × $0.04048 + GB × $0.004445) × 730, peak-weighted |
| RDS Proxy on every writer (ADR-17) | 526 | 8,410 | 24 × 2 vCPU / 96 × 8 vCPU × $0.015 × 730 |
| Third OpenSearch node per Region | 374 | 374 | 4 × $0.128 × 730 |
| Synthetics canary + 40 alarms | 214 | 214 | 4 × 43,800 runs × $0.0012 + 40 × $0.10 |
| **Added in Delivery 4** | **2,636 (+4.1 %)** | **15,810 (+1.4 %)** | |
| RDS Multi-AZ premium (kept from Delivery 3) | 3,084 | 49,336 | standby doubles the instance bill |
| **All resilience spend** | **5,720 (8.5 % of total)** | **65,146 (5.8 %)** | |

The assignment's rule of thumb — *Multi-AZ adds 2× the instance cost* — is the most expensive resilience line and the one without which NFR-12 cannot be met. For $2,636/month the Delivery 4 changes buy back ≈ 13 minutes of monthly error budget. Not included (to keep the estimate transparent): Savings Plans for the stable Fargate/RDS baseline, earlier tiering of GPS traces and sampling of raw points — the main levers to reduce the bill, which is dominated by databases (47 %) and monitoring (18 %).

## 11. End-to-End Requirements Traceability

Status legend: **Validated** — exercised by the prototype or its tests; **Analysed** — quantified by the capacity, latency, cost or error-budget model; **Designed** — specified in the architecture, not yet executed. Machine-readable version: `final_delivery/traceability/requirements_traceability.csv`.

| Req. | Services | ADRs | AWS realization | Validation | Status |
|---|---|---|---|---|---|
| FR-01 | S-03, S-01, S-02 | 01 | Cognito, JWT, Lambda authorizer, per-task IAM roles | design review | Designed |
| FR-02 | S-05, S-04, S-12 | 06 | OpenSearch (3 nodes), ElastiCache | capacity model | Designed |
| FR-03 | S-04, S-08, S-05 | 06 | RDS + S3 + `catalog.events` | design review | Designed |
| FR-04 | S-06, S-04, S-12, S-07 | 03, 08, 12 | Lambda/Fargate S-06, RDS, `idempotency_keys`, `uuid5` ids | 3 tests + evidence 01 | **Validated** |
| FR-05 | S-06 | 02, 03, 05, 13 | RDS order + history + outbox; inbox consumer | 2 tests (confirm, cancel) | **Validated** |
| FR-06 | S-08 | 09, 18 | SQS + DLQ, worker, DynamoDB conditional put | test + drill A2 | **Validated** (dedup, DLQ); rate limit designed |
| FR-07 | S-07, S-06 | 04, 08, 12 | Ledger, deterministic intents, sweeper | 2 tests (decline, crash) | Partially validated |
| FR-08 | S-09, S-10 | 07 | DynamoDB CAS, heartbeat | design review | Designed |
| FR-09 | S-11, S-09, S-10, S-12 | 02 | Zone tasks, DynamoDB CAS, EventBridge cycles | design review | Designed |
| FR-10 | S-12, S-06, S-11 | 06 | ElastiCache, S3 road graph, `eta.events` | stub C4 | Designed |
| FR-11 | S-10, S-13, S-02 | 07, 10 | DynamoDB latest, Timestream, NLB push | design review | Designed |
| FR-12 | S-14 | 02 | SQS per channel, SNS, de-dup log | design review | Designed |
| NFR-01 – 05 | all | 01, 07, 15 | 164 / 210 tasks, on-demand stores, buffering | capacity model; load test (02) | Analysed |
| NFR-06 | S-05, S-04 | 06 | CloudFront, ElastiCache, OpenSearch | design review | Designed |
| NFR-07 | S-06, S-04, S-12, S-07 | 08, 14, 15 | 3 sync calls, Proxy, static stability | latency model; load test (02) | **Analysed: 1.20 – 1.54 s** |
| NFR-08 | S-13, S-06 | 06 | DynamoDB view; `GET /v1/orders/{id}` | prototype | Validated functionally |
| NFR-09, 10 | S-10, S-13, S-14, S-11 | 07, 10 | push, EventBridge cycles | design review | Designed |
| NFR-11 | all core | 14 – 17 | Multi-AZ, static stability, Proxy, canary | error budget; drills A/B/C | **Analysed: ≈ 4.4 / 43.8 min** |
| NFR-12 | S-06, S-07 | 05, 13, 14 | RDS Multi-AZ, outbox + relay, SQS retention, Backup | tests; local C (61/61); drill C | **Validated for the slice** |
| NFR-13 | S-06, S-07, S-11, S-13 | 05, 12, 18 | idempotent consumers, deterministic ids, CAS | tests (duplicates, out of order) | **Validated** |
| NFR-14 | S-12, S-11 | 06 | on-time KPI alarm | design review | Designed (KPI) |
| NFR-15 | S-08 | 09 | token bucket, worker concurrency cap | prototype cap | Partially validated |
| NFR-16, 17 | stores | 04 | lifecycle, TTL, Redshift | cost model | Analysed |
| NFR-18, 19 | all | 01 | four Regions, Region-pinned data | design review | Designed |

The prototype validates the requirements with the highest risk — money, durability and consistency of the order — which is where the design changed most (Section 12).

## 12. Architecture Evolution Across the Deliveries

| Aspect | Delivery 2 / 3 design | Final design | Why it changed |
|---|---|---|---|
| Event publication | Outbox (relay unspecified) | Immediate publish + scheduled relay + backlog alarm | F1: an order sat in the outbox after a crash |
| Checkout order of operations | Authorize, then commit | DB check → authorize (idempotent) → commit; orphan sweeper | F2: orphan authorizations |
| Event consumers | Ordered per partition | Idempotent **and** state-machine safe, out of order tolerated | F3: reversed and duplicated deliveries |
| Health checks | Readiness includes DB/broker | `/live` only for routing; breakers per dependency | F4: DB outage would become a total outage |
| Sizing | 70 % target, floor 2 per Region | k tasks per AZ, ≤ 90 % after AZ loss | F5: saturation after task/AZ loss |
| Identifiers | Server-generated | `uuid5` from idempotency keys and event coordinates | F6: retries must be harmless |
| RDS Proxy | Order and Payment, not costed | All six clusters, costed | F8 + Scenario C |
| OpenSearch | 2 nodes | 3 nodes, 3-AZ awareness | Scenario B |
| Queue consumers | DLQ | Partial batch failures + DLQ alarm + redrive runbook | Drill A2 |
| Event routing (slice) | Every outbox event on the merchant queue | `OrderCreated` → merchant queue; terminal events → `order.events` | F9: half of S-08's messages were ignored events |
| Consumer sizing and timeouts | Global utilisation target | Consumer concurrency sized for the peak burst (queue-age alarm); each hop's timeout below its caller's by more than a cold start | F10: convergence = backlog ÷ throughput |
| Detection of database outages | EMF metric alarm | EMF alarm **plus** log-metric-filter alarm on `database_unavailable` | F11: metric pipeline can be silent |
| Error handling contract | Implicit | 503 + `Retry-After`; client retry policy with same key | Scenario C |
| Cost | $64,801 / $1,105,834 | $67,437 / $1,121,644 | resilience +4.1 % / +1.4 % |

## 13. Lessons Learned

**What the implementation revealed that the design did not show.**

- **F1 — An outbox only works if publication is retried.** The crash-after-commit test left the event unpublished until a relay existed (ADR-13).
- **F2 — Authorize-then-commit leaves orphan authorizations.** Fixed with a database check before authorizing, idempotent authorization per key and a sweeper in S-07.
- **F3 — Two messages for one order arrive in any order and more than once.** The state machine accepts implied transitions and ignores stale ones; tests deliver events reversed and duplicated on purpose.
- **F4 — Dependency-aware health checks turn a write outage into a total outage** (ADR-16).
- **F5 — "Two tasks per Region" is not high availability across three AZs.** Per-AZ arithmetic showed saturation in seven core services (ADR-15).
- **F6 — Deterministic identifiers are the cheapest resilience mechanism.** They made every retry, redelivery and redrive harmless.
- **F7 — Lab constraints shape the prototype more than the architecture does.** `LabRole` ruled out CDK; no NAT forced a VPC endpoint; Single-AZ RDS made the Scenario B gap concrete; `db.t3.micro` connection limits required consumer concurrency caps — the same reason production needs RDS Proxy.
- **F8 — Small modelling errors propagate.** RDS Proxy designed but not costed in Delivery 3; unquoted commas in a CSV; a mis-printed compute row in Delivery 4 (fixed here). Machine-readable models with a script that regenerates every table are what caught them.

**What running the deployed slice added (Floci emulation, Section 7.2).**

- **F9 — Events must be routed only to the consumers that need them.** Every outbox event went to the merchant queue, so half of S-08's messages under load were terminal events it ignores. The code now routes `OrderCreated` to the merchant queue and `OrderConfirmed`/`OrderCancelled` to an `order-events` queue (the stand-in for the D3 `order.events` topic); re-measured: the 310 terminal events of the re-run landed there and the tests assert the routing.
- **F10 — Convergence after a burst is backlog ÷ consumer throughput; timeouts must leave room for a cold start.** At 5 messages/s a 300-order burst needs ≈ 60 s to reach merchants (async p95 57 s before F9; 48 – 50 s with it, in two runs) while checkout stayed at p95 ≈ 0.2 s and nothing was lost. NFR-08's 5 s therefore depends on consumer concurrency sized for the peak burst and on the queue-age alarm; and A1 showed a client (12 s budget) giving up on calls whose function timed out (10 s) and was being replaced.
- **F11 — Instrumentation must be verified where it runs.** In the first run only the SQS-based alarm fired on the emulator, because Floci derives no metrics from Lambda or EMF logs; the logs were the reliable signal (one event per rejection). A log-metric-filter alarm on `database_unavailable` was added to the Terraform; in the second run it went to `ALARM` in every database drill while the EMF-based alarm stayed `OK`.

**What we would design differently.** (1) Define the client retry and idempotency contract in Delivery 2. (2) Size for static stability from Delivery 3, with per-AZ arithmetic. (3) Specify failure behaviour per endpoint (degrade vs fail fast) as part of each service definition. (4) Build a thin prototype earlier: a ≈ 500-line slice surfaced more design issues than any document review.

### 13.1 Limitations and future work

| Limitation | Consequence | Next step |
|---|---|---|
| Per-task capacities (e.g. 150 ops/s for S-06) are planning assumptions | Task counts could be off in either direction | Load-test each service on Fargate with `client/load_test.py` and recalibrate the model |
| The slice runs on Lambda, production on Fargate | Task replacement and ALB health checks are analysed, not measured | A Fargate + ALB variant of the slice once outside the Learner Lab |
| Learner Lab RDS is Single-AZ and an AZ cannot be taken offline | Scenario B is emulated | Fault Injection Service experiments in a full account |
| The evidence campaign ran on Floci, not in AWS | Behaviour is validated; latencies, cold-start durations and failover times are not AWS measurements | Run `prototype/run_all.sh` unchanged in the Learner Lab and compare with `evidence/floci/` |
| Latency estimates add per-hop p95 values | Upper bounds, not distributions | Replace with measured end-to-end percentiles (X-Ray) |
| Error-budget frequencies are team assumptions | Budget estimate is a model | Calibrate with RDS event history and incident data |
| Logistics domains (dispatch, routing, tracking) are designed, not prototyped | Their NFRs are analysed only | Second vertical slice: location ingestion → tracking view |
| On-demand prices only | Overstates steady-state cost | Savings Plans / reserved capacity analysis |

## 14. Conclusions

**Does the proposed architecture hold under the specified workload and failure conditions? Yes, with the Delivery 4 revisions.**

- **Workload.** 21.7 M, 51.6 M, 434 M and 1.032 B requests/hour are served by 164, 210, 960 and 2,342 Fargate tasks with checkout-path utilisation ≤ 0.60 and an estimated checkout p95 of 1.20 – 1.26 s, inside the 1.5 s target. Growth beyond 20× depends on sharding, RDS Proxy, partition salting and quotas, all planned.
- **Instance failure.** Detected in ≤ 10 s, repaired automatically in ≈ 2 min, no data loss, ≈ 31 retried checkouts.
- **Availability Zone failure.** Every core-path component fails over automatically; RPO 0 for every durable store; writes pause ≈ 40 s in one Region; p95 ≈ 1.54 s for a few minutes — the only excursion above a target.
- **Database outage.** Writes are rejected explicitly and recovered by idempotent retries; RPO 0; reads, tracking and dispatch continue.
- **SLA and cost.** ≈ 4.4 of 43.8 minutes of monthly error budget, for $67,437/month initially and $1,121,644/month at 20×; the resilience changes cost +4.1 % / +1.4 %.
- **Validation.** The vertical slice was deployed with its Terraform and run end to end on the Floci emulator in two runs — in the second, 4,310 orders, three drills, 376 failed first attempts all recovered with the same key, **0 lost orders, 0 double charges** — and its tests and drills turn the central claims (no lost orders, no double charges, explicit failure) into checks that every team member can run and defend. Latency and failover durations remain model estimates until the same scripts run in AWS.

## 15. Repository and Reproducibility

```
.
├── README.md                         # project summary and all instructions
├── final_delivery/                   # this report, paper, poster, presentation (+ src/, diagrams/, traceability/)
├── delivery_1/ … delivery_4/         # assignment, groupN_deliveryN.pdf, src/, diagrams/, cost/, evidence/
├── prototype/                        # infrastructure/ (Terraform) · src/ · client/ · chaos/ · tests/ · floci/ · setup.sh · teardown.sh · run_all.sh
├── tools/                            # build.mjs (Markdown + Graphviz → PDF), build_latex.sh, finalize_repo.ps1
└── .github/workflows/prototype-ci.yml
```

Reproduction on Floci (no AWS account; Docker required): `docker compose -f prototype/floci/docker-compose.yml up -d` → `cd prototype && ./floci/run_floci.sh` → `cd ../tools && npm run build -- delivery_4 final` (evidence in `delivery_4/evidence/floci/`; step-by-step guide for Windows and Linux in `prototype/README.md`). Reproduction in AWS Academy: start the Learner Lab → open CloudShell → `cd prototype && ./run_all.sh` → download `evidence_bundle.zip` → unzip into `delivery_4/evidence/` → add screenshots → `cd tools && npm run build -- delivery_4 final`. Local verification without AWS: PostgreSQL 16 + `pip install -r prototype/tests/requirements-dev.txt pg8000` → `python -m pytest prototype/tests`. The final commit is tagged `v1.0-final`.

## 16. References

[1] DoorDash, Inc., "DoorDash Releases Fourth Quarter and Full Year 2025 Financial Results," Feb. 2026; *Annual Report on Form 10-K for fiscal year 2024*, U.S. SEC (cited in Delivery 1).  
[2] Team 2, *DoorDash — Requirements & Workload Specification* (Delivery 1), *Software Architecture Document* (Delivery 2), *Cloud Architecture & Capacity Plan* (Delivery 3), *Prototype, Resilience & Final Architecture* (Delivery 4), Universidad Distrital, 2026.  
[3] C. A. Sierra, *Cloud Computing — Course Project Description* and *Delivery No. 1 – 4*, Universidad Distrital Francisco José de Caldas, 2026.  
[4] J. D. C. Little, "A Proof for the Queuing Formula L = λW," *Operations Research*, 9(3), 1961.  
[5] Amazon Web Services, "Failing over a Multi-AZ DB instance for Amazon RDS," *Amazon RDS User Guide*, accessed 2026-11-30.  
[6] Amazon Web Services, "Amazon RDS Proxy," https://aws.amazon.com/rds/proxy/, accessed 2026-11-30.  
[7] Amazon Web Services, "Amazon RDS Proxy pricing," https://aws.amazon.com/rds/proxy/pricing/, accessed 2026-11-30.  
[8] Amazon Web Services, "Amazon OpenSearch Service pricing," https://aws.amazon.com/opensearch-service/pricing/, accessed 2026-11-30.  
[9] Amazon Web Services, "Amazon CloudWatch pricing," https://aws.amazon.com/cloudwatch/pricing/, accessed 2026-11-30.  
[10] Amazon Web Services, *AWS Pricing Calculator*, https://calculator.aws/, accessed 2026-11-22.  
[11] C. Richardson, *Microservices Patterns*, Manning, 2018 (Saga, Transactional Outbox, CQRS, Database per Service).  
[12] H. Garcia-Molina and K. Salem, "Sagas," *Proc. ACM SIGMOD*, 1987.  
[13] M. Kleppmann, *Designing Data-Intensive Applications*, O'Reilly, 2017.  
[14] B. Beyer, C. Jones, J. Petoff and N. R. Murphy, *Site Reliability Engineering*, O'Reilly, 2016 (error budgets).  
[15] Amazon Web Services, "Static stability using Availability Zones," Amazon Builders' Library.  
[16] Amazon Web Services, "Using AWS Lambda with Amazon SQS — reporting batch item failures," *AWS Lambda Developer Guide*, accessed 2026-11-30.  
[17] S. Brown, "The C4 model for visualising software architecture," https://c4model.com/.  
[18] M. Nygard, "Documenting Architecture Decisions," 2011.  
[19] Floci, *Floci — local AWS emulator*, version 2.6.0 (MIT licence), https://floci.io/aws/ and https://github.com/floci-io/floci, accessed 2026-12-03.

## Appendix A. Local verification results

#### A.1 Automated tests (`python -m pytest -v tests`)

```text
<!-- INCLUDE ../../../delivery_4/evidence/local/pytest.txt -->
```

#### A.2 Local emulation of the request flow

The emulator (`prototype/tests/local_stack.py`) runs the real handlers behind an HTTP server with PostgreSQL 16, moto-emulated SQS/DynamoDB and threads acting as the Lambda pollers and the EventBridge schedule. Its latencies say nothing about AWS performance; only the functional outcomes matter.

<!-- INCLUDE ../../../delivery_4/evidence/local/01_end_to_end.md -->

#### A.3 Local emulation of Scenario C (PostgreSQL stopped for 30 s)

<!-- INCLUDE ../../../delivery_4/evidence/local/local_scenario_c_probe.md -->

## Appendix B. Glossary

| Term | Meaning in this project |
|---|---|
| AZ | Availability Zone — one or more isolated data centers inside an AWS Region |
| CAS | Compare-and-set; a conditional write that succeeds only if the stored version is the expected one |
| CQRS | Command–Query Responsibility Segregation; reads served from a separate, event-fed model |
| DLQ | Dead-letter queue; receives messages that failed `maxReceiveCount` times |
| Error budget | Allowed unavailability: 0.1 % of a month = 43.8 min for a 99.9 % SLA |
| Idempotency key | Client-generated key that makes a repeated request return the original result |
| Outbox | Table written in the same transaction as the business change and relayed to the broker |
| RPO / RTO | Maximum data loss / maximum time to restore service after a failure |
| Saga | Sequence of local transactions with compensations instead of a distributed transaction |
| Static stability | Keeping enough capacity in place that a failure needs no control-plane action to be absorbed |
| ρ (rho) | Utilisation of a service's tasks: offered load ÷ capacity |
