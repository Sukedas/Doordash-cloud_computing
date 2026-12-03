<section class="cover">
<div class="inst">Universidad Distrital Francisco José de Caldas<br>School of Engineering · Computer Engineering Program</div>
<div>
<div class="course">Cloud Computing · Semester 2026-III</div>
<div class="bar"></div>
<div class="title">DoorDash — Food Delivery Platform</div>
<div class="subtitle">Delivery No. 4 — Prototype, Resilience &amp; Final Architecture</div>
<div class="subtitle" style="font-size:11pt;margin-top:6px">Final Integrated Project Report · Focus domain: Order Management, Route Optimization &amp; Notifications</div>
</div>
<div class="meta">
<table>
<tr><td><b>Team</b></td><td>Team 2</td></tr>
<tr><td><b>Members</b></td><td>Daniel Felipe Barrera Suárez<br>Jaider Camilo Carvajal Marín<br>Nelson David Posso Suárez<br>Edward Julián García Gaitán<br>Julián David Cabrera Barragán</td></tr>
<tr><td><b>Professor</b></td><td>Eng. Carlos Andrés Sierra, M.Sc.</td></tr>
<tr><td><b>Repository</b></td><td>GitHub · tag <code>v1.0-final</code> · prototype in <code>prototype/</code></td></tr>
<tr><td><b>Date</b></td><td>December 2026</td></tr>
</table>
</div>
</section>

<!-- TOC -->

## 1. Executive Summary

This report closes the four-delivery arc of the course project for a DoorDash-style food delivery platform and answers the question posed by Delivery 4: *does our design actually hold?*

**Delivery 1** defined the problem and the workload: 10 use cases, 12 functional requirements, 19 non-functional requirements and a workload model of **21.7 M requests/hour on average and 51.6 M at peak**, **75,000 orders/hour** at peak, **99.9 % monthly availability** for the core ordering path (43.8 min of downtime per month), **RPO = 0** for orders and payments, recovery from the loss of a data center in **≤ 15 min**, checkout **p95 < 1.5 s** and status convergence in **≤ 5 s** [1]. **Delivery 2** produced a cloud-independent architecture of **15 services** (S-01 – S-15), service-owned polyglot data, an orchestrated place-order saga, a transactional outbox and **10 ADRs** [2]. **Delivery 3** mapped it to an **active-active, four-Region AWS deployment** (ECS on Fargate, RDS Multi-AZ, DynamoDB, MSK, SQS/SNS/EventBridge), sized at **118 / 164 tasks** (average / peak) and **818 / 2,060 tasks at 20×**, for **$64,801 / month** initially and **$1,105,834 / month** at 20× [3].

Delivery 4 contributes three things:

1. **A vertical slice of the most critical workflow — placing an order — built for AWS Academy and executed on the Floci AWS emulator.** A client calls **Amazon API Gateway**, a **Lambda** implementation of S-06 commits the order, its idempotency key and an **outbox** row to **Amazon RDS for PostgreSQL** in one transaction and publishes `OrderCreated` to **Amazon SQS**; an S-08 Merchant Integration **worker** consumes it, records the transmission in **Amazon DynamoDB** and answers through a second queue, after which S-06 moves the order to `CONFIRMED` (or `CANCELLED` with a payment void). Everything is provisioned by **Terraform** through `prototype/setup.sh`, is reproducible from `prototype/README.md`, has **10 automated tests** against a real PostgreSQL and ships **drill scripts for the three failure scenarios**. The whole campaign — deployment, end-to-end demo, load test and the three drills — was run on **Floci**, an open-source emulator that runs the Lambda functions and PostgreSQL as real containers: **4,310 orders, 376 failed first attempts all recovered with the same key, 0 lost orders, 0 duplicate payment intents** (second of two runs, on a Windows laptop); it also produced three new findings (F9 – F11) that changed the code and the Terraform (Sections 2 – 3, 9).
2. **A resilience analysis** of an instance failure, an Availability Zone failure and a 2–5 minute database outage, with detection, failover, recovery, data loss and user impact quantified per scenario (Section 4). The analysis found that the Delivery 3 sizing was **not statically stable**: regional floors of two tasks and task counts that are not multiples of three leave several checkout-path services above 100 % utilisation after losing one task (up to **1.075**) or one AZ (up to **1.125**).
3. **A revised final architecture** with eight new ADRs (ADR-11 – ADR-18), AZ-balanced sizing, RDS Proxy on every cluster, a third OpenSearch node per Region, separated liveness/readiness checks, synthetic checkout canaries, and a client retry contract built on mandatory idempotency keys (Sections 5–6).

| Result | Delivery 3 | Delivery 4 (final) |
|---|---:|---:|
| Fargate tasks, average / peak | 118 / 164 | **164 / 210** |
| Fargate tasks at 20×, average / peak | 818 / 2,060 | **960 / 2,342** |
| Worst checkout-path utilisation after losing one task / one AZ (peak) | 1.075 / 1.125 (saturated) | **0.78 / 0.806** |
| Estimated checkout p95: normal / peak / AZ failure | 1,326 / 1,296 ms / saturated | **1,200 / 1,227 / 1,542 ms** |
| Client-visible checkout outage on a database failover | 60 – 120 s | **≤ 40 s (est., RDS Proxy)** |
| Monthly cost, initial / 20× | $64,801 / $1,105,834 | **$67,437 / $1,121,644** |
| Cost of the Delivery 4 resilience changes | — | **+$2,636 (+4.1 %) / +$15,810 (+1.4 %)** |
| Estimated monthly downtime of the ordering path (assumptions in §4.5) | ≈ 17.8 min | **≈ 4.4 min of 43.8 min** |

**Conclusion.** With the Delivery 4 revisions the architecture holds the specified workload, its 20× growth and the three failure scenarios inside the 99.9 % SLA and the RPO = 0 objective; the only case that exceeds the 1.5 s p95 target is the few minutes after an AZ loss at peak (1.54 s), which the monthly p95 absorbs. The resilience improvements cost about 4 % of the initial bill and are justified by the error budget they protect (Section 10).

<div class="callout"><div class="callout-title">How to read the evidence in this report</div>
Sections 3.2 and 4.x embed the files that the prototype scripts wrote to <code>delivery_4/evidence/floci/</code> when the slice was deployed with its unchanged Terraform on <b>Floci</b>, an open-source AWS emulator that runs the Lambda functions and the RDS PostgreSQL instance as real containers (Section 3.2 states what the emulator reproduces and what it does not). These are <b>emulator measurements, never AWS measurements</b>: functional outcomes (status codes, recovery, lost or duplicated orders) are evidence; latencies are not compared with the AWS targets, which remain model estimates. The same scripts write to <code>delivery_4/evidence/</code> when run in the AWS Academy Learner Lab. Section 3.1 and Appendix A contain the automated tests and an earlier in-process emulation (real PostgreSQL, SQS/DynamoDB emulated with <i>moto</i>).</div>

## 2. Prototype Description

### 2.1 Scope: the place-order vertical slice

The assignment asks for a slice centred on the most critical or complex workflow; for DoorDash that is **order placement** (UC-02). It is the workflow that carries money (FR-07), the strictest consistency rules (no double charge, NFR-13), the RPO = 0 objective (NFR-12) and the checkout latency target (NFR-07), and it starts the saga that every other domain depends on (ADR-03). The slice implements, end to end, the steps of the Delivery 2 saga up to merchant confirmation:

![Figure 1. Vertical slice — AWS services as provisioned by Terraform; executed on the Floci emulator (numbers follow one order)](../diagrams/prototype_slice.svg)

| Step | Component | Delivery 2/3 element it validates |
|---|---|---|
| 1 | Client → API Gateway HTTP API, `POST /v1/orders` with `Idempotency-Key` | C1, S-01 edge, throttling |
| 2 | API Gateway → Lambda `order-api` (AWS_PROXY, payload v2) | S-06 Order Service, stateless compute |
| 3 | One PostgreSQL transaction: idempotency key + order + items + state history + outbox row | ADR-04 (relational for orders), ADR-05 (outbox), NFR-13 |
| 4 | Best-effort publish of `OrderCreated` to SQS through a VPC interface endpoint; an EventBridge-scheduled relay republishes anything left behind | ADR-05, D3 §6.2 Q1 queue |
| 5–6 | Lambda `merchant-worker` (SQS event source, partial batch failures) records the transmission in DynamoDB with a conditional write | S-08, ADR-09, idempotent consumer (ADR-02) |
| 7–9 | Worker emits `OrderTransmitted` and `MerchantOrderAccepted/Rejected` to the inbox queue; Lambda `order-events` applies them to the state machine and writes `OrderConfirmed`/`OrderCancelled` to the outbox | ADR-03 saga, FR-05 state machine, compensation |
| 10 | Client reads `GET /v1/orders/{id}` | NFR-08 status read |

Collaborators that are not part of the slice keep their Delivery 2 contract but are stubbed inside S-06 with deterministic behaviour: **C3 ValidateCart** (S-04), **C4 QuoteWindow** (S-12) and **C5 Authorize** (S-07, 120 ms simulated latency; token `tok_decline` declines). This keeps the slice inside Learner Lab limits while preserving the synchronous call order and failure semantics of checkout.

### 2.2 AWS services and configuration

| Layer | Resource (Terraform) | Configuration | Why |
|---|---|---|---|
| Edge | `aws_apigatewayv2_api` HTTP API, `$default` stage | 3 routes; throttling 100 rps / burst 200; detailed metrics | Managed entry point required by the slice; HTTP API is the low-latency, low-cost variant |
| Network | VPC `10.10.0.0/16` (the us-east-1 CIDR of D3), private app subnets `10.10.11-12.0/24`, data subnets `10.10.21-22.0/24` in 2 AZs | No Internet Gateway, no NAT; SQS interface endpoint; 3 security groups (app → data :5432, app → endpoint :443) | D3 tiering and least-privilege network paths; avoids NAT cost in the lab |
| Service | 4 Lambda functions from one S-06 package: `order-api` (512 MB, 10 s), `order-events` (20 s), `outbox-relay` (30 s), `order-admin` (60 s) | Python 3.12, in VPC across both AZs, `LabRole` | Stateless S-06 compute; admin runs migrations and verification |
| Database | `aws_db_instance` PostgreSQL 16, `db.t3.micro`, 20 GB gp2 | Encrypted, private, TLS enforced by RDS, backups 1 day, `multi_az` variable | ADR-04 relational order store; Learner Lab classes |
| Queue | `merchant-orders` and `order-inbox` SQS queues, each with a DLQ | SSE-SQS, long polling 20 s, visibility 30 s / 60 s (6× / 3× function timeout), `maxReceiveCount` 5, retention 14 d | D3 Q1 work queue + merchant events; no message is ever dropped |
| Worker | Lambda `merchant-worker` (outside the VPC) | Batch 5, `ReportBatchItemFailures`, maximum concurrency 5 | S-08; only functions that need RDS are placed in the VPC |
| Worker store | DynamoDB `merchant-transmissions` | On-demand, PK `order_id`, PITR, TTL 7 d | Service-owned store of S-08; conditional write gives idempotency |
| Scheduling | EventBridge rule `rate(1 minute)` → `outbox-relay` | — | D3 §6.2 schedulers replace in-process timers |
| Observability | 14 CloudWatch alarms → SNS topic, dashboard, JSON logs, EMF custom metrics, a log-metric filter (F11) | 5xx, p95 latency, function errors, DLQ not empty, queue age, `DbUnavailable`, `OutboxPending`, RDS CPU | Detection signals used in Section 4 |

### 2.3 API contract implemented

| Request | Responses |
|---|---|
| `POST /v1/orders` + header `Idempotency-Key` (8–64 chars) | **201** order created (`location` header) · **201 + `idempotent-replay: true`** same key, same body · **400** validation · **402** payment declined, no order · **409** key reused with another body · **503 + `retry-after: 5`** order store unavailable, nothing created · **429** edge throttling |
| `GET /v1/orders/{orderId}` | **200** order, items and full state history · **404** · **503** |
| `GET /health` · `GET /health?deep=true` | Liveness (no dependencies) · readiness including a database round trip |

The order identifier is derived from the idempotency key (`uuid5`), and so is the payment intent of the authorization stub. A retried checkout can therefore never mint a second order or a second authorization, even when the first attempt committed but its response was lost.

### 2.4 Implementation decisions

| Decision | Alternative considered | Reason |
|---|---|---|
| **Lambda instead of ECS Fargate** for the slice (ADR-11) | Fargate service behind an ALB, as in D3 | The slice must run inside Learner Lab limits and sessions; Lambda needs no image registry or load balancer and its event-source mappings reproduce the D3 queue-worker scaling. Production stays on Fargate because of steady high utilisation and long-lived connections (S-02, S-11). |
| **Terraform** + `setup.sh` | CloudFormation; AWS CDK (used by the course guides) | Learner Lab cannot create IAM roles, so CDK bootstrap fails; Terraform reuses `LabRole` directly and runs in the Learner Lab terminal. |
| **SQS inbox for `merchant.events`** | MSK topic, as in D3 | MSK is outside the slice budget; the inbox has the same at-least-once, out-of-order semantics that consumers must tolerate (ordering by aggregate is restored by the state machine, ADR-02). |
| **Outbox + immediate publish + scheduled relay** (ADR-13) | Relay only; dual write | Immediate publish keeps the normal path fast; the relay closes the gap when the function dies between commit and publish (tested). |
| **Fail fast with 503** when the database is unavailable (ADR-14) | Buffer checkout writes in a queue | Checkout must return a definitive answer with payment authorization (ADR-08); a buffered order would be "accepted" without durability of the saga state. |
| **DB ping before authorization** | Authorize first, as in D2 | Prevents authorization holds for orders that cannot be committed (finding F2, §9). |
| Credentials in an encrypted Lambda environment variable | Secrets Manager + endpoint | Lab simplification only; the production design keeps Secrets Manager with rotation (D3 §8.2). |
| `db.t3.micro`, Single-AZ by default; `db_multi_az` variable | Multi-AZ always | Learner Lab RDS restrictions; the drills run either way and document the difference. |
| **Evidence run on Floci** (ADR-11, amended) | AWS Academy run only; in-process emulator only (Appendix A) | Same Terraform via the `aws_endpoint` variable; real Lambda containers, PostgreSQL 16, SQS redrive, timeouts and reserved concurrency exercise the slice as deployed, at no cost and repeatably. Physical AZs, Multi-AZ failover and AWS latencies stay analysed (§3.2). |

Prototype cost while deployed is approximately **$0.04 – $0.05 per hour** (RDS `db.t3.micro` plus two endpoint interfaces; requests are negligible). `teardown.sh` destroys every resource. On Floci the cost is zero.

## 3. Prototype Evidence

### 3.1 Verification independent of the lab

The slice logic is covered by `prototype/tests/test_vertical_slice.py`, which runs the real handlers against **PostgreSQL 16** with SQS and DynamoDB emulated by *moto*; the same suite runs in GitHub Actions (`.github/workflows/prototype-ci.yml`) together with `terraform validate`.

| Test | Property verified |
|---|---|
| `test_checkout_creates_order_and_publishes_event` | 201, totals, `OrderCreated` on the queue, outbox drained |
| `test_idempotent_replay_and_conflict` | same key → same order and `idempotent-replay`; other body → 409; one order only |
| `test_validation_and_decline` | 400 without key / with empty cart; 402 on decline and **no order without authorization** |
| `test_crash_after_commit_is_recovered_by_retry_and_relay` | crash between commit and reply: retry replays, relay publishes, **0 duplicate payment intents** |
| `test_full_async_flow_confirmed_and_duplicates` | worker → inbox → `CONFIRMED`; events delivered **twice and reversed** still give the correct history; redelivery re-emits identical event ids |
| `test_merchant_rejection_cancels_order` | compensation: `CANCELLED` + `OrderCancelled` with `payment_action = VOID` |
| `test_worker_failure_reports_partial_batch` | only the failed message is returned to SQS |
| `test_database_unavailable_returns_503_and_batch_failures` | 503 + `Retry-After`; liveness stays 200; consumers and relay fail softly |
| `test_health`, `test_admin_verify` | health endpoints; verification tooling used by the drills |

Result of the last run: **10 passed** (Appendix A). A local emulation of the whole slice with a 30-second database stop recovered **61 of 61** rejected checkouts with their original keys and left **0 duplicate payment intents** (Appendix A.3).

### 3.2 Evidence from the deployed slice (Floci emulation run)

The slice was deployed with its unchanged Terraform on **Floci 2.6.0** [13], an open-source AWS emulator, and exercised with the same scripts written for the Learner Lab (`prototype/floci/run_floci.sh`: `setup.sh` → `demo_flow.py` → `load_test.py` → `collect_evidence.sh` → Scenarios A, B, C). Floci ran **every Lambda function as its own container** (Python 3.12 runtime), the RDS instance as a **PostgreSQL 16 container with persistent storage**, and emulated API Gateway v2, SQS (event-source mappings, visibility timeouts, DLQs, redrive), DynamoDB, the EventBridge schedule, CloudWatch Logs and the alarms (metric data only for SQS and log-metric filters, see below). All **63** managed Terraform resources were created, including the migration Lambda that built the schema (9 statements) in the emulated RDS.

The slice was executed on Floci **twice** on 3 December 2026. The **first run** (15:00 – 15:41 UTC) used a Linux sandbox without registry access — locally built images with TLS on and OpenTofu — and is the source of finding F9 (§9); its files are archived in `delivery_4/evidence/floci/run1_linux/`. The **second run** (16:49 – 17:47 UTC), whose files are embedded below, used a **Windows 11 workstation with Docker Desktop**, the stock Floci images (PostgreSQL TLS off, `db_ssl = disable`) and Terraform 1.17, with F9 and F11 already in the code; it shows that the campaign reproduces from the repository on an ordinary laptop. Running it under Git Bash exposed two portability defects in the evidence scripts, both fixed: Git Bash rewrote the log-group argument `/aws/lambda/…` into a Windows path, and the probe's verification payload (≈ 1,000 idempotency keys, > 32 KB) exceeded the Windows command-line limit. Because of the second defect, Scenarios B and C were executed twice in the second run; the files below are from the repeated execution, and the order totals in Evidence 0 include both.

**What the emulator does and does not reproduce** — and therefore how each block below must be read:

| Aspect | On Floci | How it is used in this report |
|---|---|---|
| Business flow (idempotency, outbox, saga) | Same code, real containers, real PostgreSQL | **Evidence** (directly comparable with AWS) |
| Lambda faults, SQS redrive | Enforced by the emulator | **Evidence** for Scenario A |
| Lambda cold starts | Real (new containers start when concurrency rises) | Qualitative evidence; durations are host-dependent |
| SQS → Lambda pollers | 1 poller, 1 batch/s per mapping (AWS starts 5 concurrent pollers and scales up) [11] | Asynchronous completion under a burst is **not** an AWS latency |
| Network latency | Loopback | Checkout latency is a **lower bound**, not compared with the 1.5 s target |
| AZs, subnets, security groups | API objects only | Scenario B evacuation is control-plane only; Scenario C partition is reproduced by freezing the database container (`docker pause`) |
| CloudWatch metrics and alarms | Alarms evaluated; metric data only for SQS queues and log-metric filters — no AWS/Lambda, API Gateway, RDS or EMF custom metrics | Queue and log-based alarms are evidence (they fired); the other alarms stay `OK` and detection is shown through the logs (F11) |
| RDS reboot | Container recreated on the same storage | Reproduces a reboot; **Multi-AZ failover and RDS Proxy are not modelled** — their 60 – 120 s / ≈ 40 s figures stay model estimates [5], [6] |

**What the run showed (Evidence 0 – 2).**

- **End to end (Evidence 1).** Every contract of §2.3 behaved as designed: deep health 200; checkout 201 in 403 ms (first request on a new execution environment); replay with the same key 201 + `idempotent-replay` in 26 ms; same key with another body 409; declined card 402 with no order; the saga reached `CONFIRMED` 7.2 s after creation and a closed store produced `CANCELLED` with a payment `VOID` 3.7 s after creation.
- **Load (Evidence 2).** 300 checkouts at client concurrency 8 (22.7 req/s): **300 × 201, 0 errors**, checkout p50 178 ms / p95 248 ms. The p99 (4.57 s) comes from 11 requests (3.7 %) between 2.3 and 4.8 s, the new execution environments the emulator started when concurrency rose from 1 to 8 — **cold starts are the tail** (without them p95 = 221 ms). Asynchronous completion (201 → `CONFIRMED`) had p50 23.3 s and p95 47.8 s: the burst put 300 `OrderCreated` messages on the merchant queue and the emulator drains it at one batch of 5 per second, so the queue **absorbed the burst without loss** and every sampled order converged — the behaviour the design needs — but the time is an emulator artefact (F10, §9). In the first run, before the F9 routing change, the same burst also carried the 300 terminal events and the p95 was 57.4 s.
- **Integrity.** The admin function checks the database after every drill (Evidence 3 – 5) and at the end (Evidence 0): every order has exactly one idempotency key, **0 duplicate payment intents**, outbox pending 0, every published event processed, both DLQs empty.

<!-- INCLUDE ../evidence/floci/01_end_to_end.md -->

<!-- INCLUDE ../evidence/floci/02_load_test.md -->


## 4. Resilience Analysis

Each scenario is analysed for the **production architecture** (Delivery 3 as revised in Section 6) at **peak load** — the worst case — and is then exercised on the prototype with a drill script. Numbers come from the capacity model in `delivery_4/cost/final_model.py`, AWS documented behaviour and the prototype configuration. Times are measured from the moment of failure (*t₀*).

Shared facts used below: at peak, us-east-1 carries 45 % of traffic, i.e. `75,000 × 0.45 / 3,600 ≈ 9.4` checkouts/s; RDS Multi-AZ failover "typically" takes **60 – 120 s** [5]; RDS Proxy routes directly to the new primary, bypassing DNS caches, and AWS states it reduces failover times by **up to 66 %** [6]. The client retry contract (ADR-14) is exponential backoff from 0.5 s to 8 s with jitter, honouring `Retry-After`, for up to 4 minutes, always with the same `Idempotency-Key`.

### 4.1 Scenario A — one application instance fails

*An S-06 Order task (production) or a Lambda execution environment (prototype) becomes unresponsive at peak.*

| Dimension | Analysis |
|---|---|
| **Detection** | The public/internal ALB health check (`GET /live`) runs every **5 s** with an unhealthy threshold of **2** → target marked unhealthy in **≤ 10 s** (D3 used 10 s × 2 = 20 s; changed by ADR-16). The ECS container health check (same endpoint, 10 s × 3) flags the task in ≤ 30 s and ECS stops it. CloudWatch alarms: `UnHealthyHostCount ≥ 1` (1 min) and 5xx rate; the synthetic checkout canary detects user impact within 1 min. |
| **Failover** | Automatic. After ≤ 10 s the ALB stops routing new requests to the target; requests already sent to the frozen task fail on the ALB target timeout. During the window the target received 1/3 of us-east-1 checkouts (3 S-06 tasks, k = 1 per AZ): `9.4 / 3 × 10 s ≈ 31` checkouts. |
| **Recovery** | ECS replaces the task to restore the desired count: Fargate launch + image pull + start ≈ 60 – 90 s, plus 2 healthy checks (10 s) → full capacity in **≈ 1.5 – 2 min**, without human action. Meanwhile the two survivors run at **ρ = 0.78** (Delivery 3: up to **1.075** in Regions with a 2-task floor, i.e. saturated). Lambda (prototype): the crashed environment is discarded and the next invocation starts a new one (cold start with VPC + TLS to RDS, ≈ 1 – 2 s). |
| **Data loss** | **None.** Uncommitted work is rolled back by PostgreSQL. A checkout that committed before the crash is returned by the idempotent retry, and its event is published by the outbox relay within ≤ 60 s. Queued messages held by a dead worker become visible again after the visibility timeout (30 s) and are redelivered; consumers deduplicate by deterministic event id. |
| **User impact** | ≈ 31 checkouts in one Region see a 502/504, are retried automatically and succeed on a healthy task (+1 – 3 s); no duplicate charges. Other users see p95 ≈ **1.48 s** (model, §7) for ≈ 2 min. Asynchronous paths (merchant transmission) are delayed by up to one visibility timeout. |

**Prototype drill (`chaos/scenario_a.sh`).** A1 injects `crash_after_commit` in 30 % of `order-api` invocations for 30 s and `hang` (function runs into its 10 s timeout) in 10 % for 30 s while the probe places 2 orders/s; A2 makes the worker fail every message, shows the 5 receives and the DLQ, fixes it and redrives the DLQ with `start-message-move-task`; A3 sets the worker's reserved concurrency to 0 (no instance can run), shows the backlog, restores it and measures the drain.

**Result on Floci.** *A1:* 240 checkouts in 120 s; the 78 s failure window produced **22 × 500** (crash after commit) and **3 client timeouts** (hung invocations killed by the emulator at the 10 s function timeout, answered after the probe's 12 s budget); **25 / 25** were recovered by retrying with the same key, **240 / 240** acknowledged orders exist exactly once and **0** duplicate payment intents. When chaos stopped the outbox was already empty (replays and the relay had published every committed order, including those whose invocation crashed after commit); 2 orders were still in the asynchronous saga (`PAYMENT_AUTHORIZED`) and were `CONFIRMED` a minute later. *A2:* with the worker failing every message, each message was received 5 times (30 s visibility) and all **10** reached the DLQ after ≈ 130 s; the redrive emptied the DLQ and the source queue in **≤ 20 s**. The DLQ sat non-empty for ≈ 10 s, less than the alarm's 60 s period, so the DLQ alarm stayed `OK` in this run (in the first run, with a longer interval, it went to `ALARM` and back). *A3:* with reserved concurrency 0 the backlog grew to 30 messages and drained **55 s** after concurrency was restored. Final state: 0 lost messages, 0 duplicates. Lesson for the timeout chain: a client budget only 2 s above the function timeout is too tight when a replacement environment must start (F10, §9).

<!-- INCLUDE ../evidence/floci/03_scenario_a.md -->

**Improvements and cost-effectiveness.** (1) Health check 5 s × 2 instead of 10 s × 2 halves the error window — no cost. (2) AZ-balanced sizing (ADR-15) removes the saturation caused by 2-task floors — part of the +$1,523/month in §8. (3) Idempotent client retries turn the remaining errors into latency — no infrastructure cost. (4) Synthetic canary to detect silent failures — $214/month for all four Regions. With these, an instance failure costs ≈ 1 s of equivalent downtime, so Scenario A is no longer a meaningful consumer of the 43.8-min budget.

### 4.2 Scenario B — one Availability Zone becomes unavailable

*AZ a of us-east-1 goes offline at peak, taking one third of the tasks, the ALB node in that AZ, and the RDS primaries, Redis primary, MSK broker and OpenSearch node placed there.*

| Dimension | Analysis |
|---|---|
| **Detection** | ALB/NLB health checks fail for every target in the AZ within **10 s**; the load balancer removes its node IP in that AZ from DNS (60 s TTL). RDS Multi-AZ monitoring detects loss of the primary host/network and starts a failover automatically [5]. MSK detects broker loss within seconds and re-elects partition leaders. CloudWatch: per-AZ `UnHealthyHostCount`, RDS event "Multi-AZ instance failover started" (event subscription → SNS), canary failures. The Region is **not** evacuated: Route 53 health checks stay green because two AZs serve traffic. |
| **Failover** | *Automatic:* ALB stops routing to the AZ (≤ 10 s); clients using a cached IP of the dead ALB node retry another (≤ 60 s); RDS promotes the synchronous standby (60 – 120 s, ≈ 40 s client-perceived with RDS Proxy); ElastiCache promotes the replica; MSK continues with RF = 3 and `min.insync.replicas = 2`; DynamoDB, SQS, SNS, S3 and Timestream are regional and unaffected; ECS starts replacement tasks in the surviving AZs (1 – 5 min, capacity permitting). *Manual (decision only):* for a gray failure (AZ partially working) the on-call engineer starts an **Application Recovery Controller zonal shift** to drain the AZ; no other manual step is on the ordering path. |
| **Timeline** | t₀+10 s routing stops · t₀+40 s (Proxy) / t₀+120 s (direct) writes to clusters whose primary was in AZ a resume · t₀+60 s DNS cleaned · t₀+1–5 min task count restored · then normal. |
| **Recovery** | When the AZ returns, RDS rebuilds the standby there (the new primary stays put; no failback), ECS **AZ rebalancing** redistributes tasks, OpenSearch reallocates replicas, Redis re-adds a replica. **Split-brain risks:** RDS has one writer endpoint and the Proxy follows it; MSK disables unclean leader election; Dispatch writes assignments with a conditional version check in DynamoDB (no order assigned twice even if two Dispatch tasks believe they own a zone during rebalance); a former Redis primary returns as replica and its unreplicated writes are discarded (cache only). |
| **Data loss (RPO)** | RDS Multi-AZ: **0** (synchronous replication). DynamoDB, S3, SQS, Timestream: **0** (regional, multi-AZ). MSK: **0** for `acks=all` producers. OpenSearch: **0** for acknowledged writes (replicas), and the index is rebuildable from `catalog.events`. ElastiCache: last ≈ 1 s of asynchronous replication — cache and latest-position data only, rebuilt within one 5 s location cycle. S-02 WebSocket connections in the AZ are lost (clients reconnect). |
| **User impact** | In us-east-1 only (45 % of users): checkout writes fail for ≈ 40 s (≤ 120 s without Proxy) if the Order or Payment primary was in AZ a, and are retried automatically; one third of in-flight requests fail once; with static stability the remaining capacity runs at **ρ ≤ 0.806** and checkout p95 ≈ **1.54 s** for ≈ 5 min. Live tracking falls back to 10 s polling for clients that were connected to the AZ. Other Regions are unaffected. With the Delivery 3 sizing the same event pushed S-01, S-05, S-06, S-10, S-11, S-12 and S-13 above 100 % utilisation (ρ from 1.002 to 1.20) until scale-out — and scale-out is least reliable precisely during AZ events. |

**Prototype drill (`chaos/scenario_b.sh`).** Learner Lab cannot take an AZ offline and fault-injection tooling is not available to us there, so the drill reproduces its effects in the AZ that hosts the RDS primary: (1) every in-VPC function is moved to the surviving AZ's subnet while the probe runs; (2) the database leaves the failed AZ — forced failover if Multi-AZ, reboot otherwise; (3) the functions are rebalanced. With the lab's Single-AZ database, step 2 shows exactly the gap that production closes with Multi-AZ: a real AZ loss would make the order database unavailable until it is restored from a point-in-time backup (RPO ≤ 5 min, RTO tens of minutes) — unacceptable against NFR-12.

**Result on Floci.** 839 checkouts in 420 s. Re-pointing the four in-VPC functions to one subnet caused **no errors** (on Floci this step is control-plane only: the emulator has no physical AZs). The reboot recreated the database container on the same storage: **4 × 503** in a **2.0 s** window, all recovered by retry in ≤ 3.2 s, **839 / 839** orders present, **0** duplicates. The emulated outage is far shorter than a real one; what the drill establishes is the *behaviour* — explicit 503, no acknowledged order lost, automatic recovery — while the duration of a Multi-AZ failover (60 – 120 s, ≈ 40 s with Proxy) and the tens of minutes of a Single-AZ restore remain the documented AWS figures used in §4.5.

<!-- INCLUDE ../evidence/floci/04_scenario_b.md -->

**Improvements and cost-effectiveness.** (1) **AZ-balanced static stability** (ADR-15): +$1,523/month initial, +$6,814 at 20×. Without it, an AZ loss at peak overloads seven core services for the 3-min scale-out evaluation plus task launch; with a conservative 15 min of degradation per event this alone is ≈ 1.25 min/month of the budget (§4.5). (2) **Third OpenSearch node with 3-AZ zone awareness**: +$374/month; with two nodes the loss of one AZ left a single node holding all primaries, with no quorum margin and a manual recovery risk for discovery search (S-05, part of the core path). (3) **Multi-AZ RDS** — already in Delivery 3 — is the largest resilience item: **$3,084/month initially and $49,336 at 20×** over Single-AZ; it is the only option that meets RPO = 0 and the 15-min recovery of NFR-12 for an AZ loss. (4) Zonal-shift runbook — no cost. All four are justified (§4.5).

### 4.3 Scenario C — the database becomes temporarily unavailable (2 – 5 min)

*The primary of the Order cluster is unreachable for 2 – 5 minutes: unplanned failover, maintenance reboot or network partition.*

| Dimension | Analysis |
|---|---|
| **Detection** | Per request: connection attempts time out after **3 s** (`DB_TIMEOUT_SECONDS`), or the server closes sessions with SQLSTATE `57P01 admin_shutdown`; the data layer maps both to `DatabaseUnavailable`. A circuit breaker opens after 5 consecutive failures in 10 s, so further requests fail in milliseconds instead of waiting 3 s (half-open probe every 5 s). Service level: custom metric `DbUnavailable` (alarm at 1/min), RDS event subscription ("failover started/completed"), 5xx alarm, canary. Health checks are **deliberately not** used: readiness that depends on the database would mark every S-06 task unhealthy at once and turn a write outage into a full outage of reads too (ADR-16). |
| **Failover** | With Multi-AZ, RDS promotes the standby in **60 – 120 s**; RDS Proxy keeps the application connections and re-routes them, so the client-perceived interruption is estimated at **≈ 40 s** (66 % of 120 s). In-flight transactions on the failed primary are rolled back (no commit acknowledged to the client is lost); in-flight queries return errors and the requests answer 503. A **network partition** or a maintenance window cannot be shortened by failover: writes stay unavailable for its whole duration (2 – 5 min). |
| **Recovery** | Automatic. The prototype drops the broken connection and opens a new one on the next request (`db.reset()`); in production the pool validates connections and RDS Proxy reconnects to the new primary. Inbox consumers returned their messages as batch failures; SQS redelivers them after the 60 s visibility timeout and the backlog drains in seconds. The outbox relay publishes rows committed just before the outage within ≤ 60 s. Clients retry with the same key and receive their order. |
| **Data loss** | **RPO = 0.** Committed transactions are synchronously on the standby (Multi-AZ) or on the instance's storage (reboot). Writes attempted during the outage are **rejected with 503, never queued or silently dropped**; events waiting for the database stay in SQS (14-day retention) or MSK (7 days). |
| **User impact** | *Fails:* placing an order (503 `ORDER_STORE_UNAVAILABLE`, "No order was created. Retry with the same Idempotency-Key…"; the app retries for up to 4 minutes, then shows *"We couldn't place your order right now — you have not been charged"*), cancelling an order, order history pages (served from the read replica when only the primary is down). *Keeps working:* browsing and search (OpenSearch, ElastiCache), live tracking and status (S-13 view in DynamoDB), Dasher flows and dispatch (DynamoDB), notifications (queued). At peak in us-east-1, a 5-minute outage delays `9.4 × 300 ≈ 2,800` checkout attempts; a ≈ 40 s failover delays ≈ 380. |

**Prototype drill (`chaos/scenario_c.sh [--hold 180]`).** The probe places 2 orders/s; the script reboots the RDS instance (with `--force-failover` when Multi-AZ) and, with `--hold`, also revokes the PostgreSQL ingress rule for the requested time. Security groups are stateful, so revoking the rule alone does not cut established connections; the reboot drops them and the revoked rule keeps S-06 partitioned for the full 2 – 5 minutes. The probe then retries every rejected order with its original key and the admin function verifies that each acknowledged order exists exactly once.

**Result on Floci (reboot + 180 s partition).** On Floci security groups are not enforced, so `scenario_c.sh` reproduces the partition by freezing the database container (`docker pause`) right after the reboot: TCP connections hang exactly as on a black-holed path. Of 1,020 checkouts in 510 s, **347 were rejected with 503** during a **178.2 s** window (first within 1 s of the reboot, last when the partition healed) — every one carrying `Retry-After: 5` and logged as `database_unavailable`. **347 / 347** were recovered by retrying with the same key (p50 0.2 s, max 2.8 s after the database returned), **1,020 / 1,020** acknowledged orders exist, **0** duplicate payment intents, the outbox and the inbox drained without intervention, and successful checkouts outside the window kept p50 175 ms / p95 198 ms. This is Scenario C's central claim — *writes fail explicitly and are never lost or duplicated* — demonstrated for a 3-minute outage, inside the 2 – 5 min range of the assignment. Two observations: Floci publishes no Lambda or custom (EMF) metrics, so the `DbUnavailable` and 5xx alarms stayed `OK`, while the **log-metric-filter alarm added for F11 (`db-unavailable-logs`) went to `ALARM` in every database drill** (Evidence 0: 4 transitions, B and C each executed twice); and the measured window equals the outage, confirming that without a failover target a partition costs its full duration (§4.5).

<!-- INCLUDE ../evidence/floci/05_scenario_c.md -->

The state of the whole slice after the second run — 4,310 orders, 4,310 idempotency keys, 0 duplicate payment intents, empty outbox, inbox and DLQs (8,620 events published and 8,620 processed), 351 `database_unavailable` log events and the alarm history — is captured in Evidence 0:

<!-- INCLUDE ../evidence/floci/00_deployment.md -->

**Improvements and cost-effectiveness.** (1) **RDS Proxy on all six clusters** (ADR-17): +$526/month initially, +$8,410 at 20×. With 24 checkout-critical failover events per month across the four Regions (§4.5), cutting each from ≈ 120 s to ≈ 40 s saves ≈ 8 min/month of budget — the most cost-effective change in this delivery. (2) **Fail-fast 503 + idempotent retry + circuit breaker** (ADR-14): engineering only. (3) **Liveness/readiness separation** (ADR-16): no cost. (4) **Aurora PostgreSQL** (faster failover, shared storage) was evaluated and **deferred**: it would require migrating 24 – 96 clusters and costs roughly 20 % more per instance-hour, while RDS Multi-AZ + Proxy already keeps Scenario C at ≈ 4 min/month, about 9 % of the budget. (5) A read model for order history (S-13 already serves status) would remove the remaining read failure; not adopted because the read replica covers primary-only outages.

### 4.4 Summary of the three scenarios

| | A — instance | B — Availability Zone | C — database 2 – 5 min |
|---|---|---|---|
| Detection | ≤ 10 s (ALB) | ≤ 10 s (ALB), RDS automatic | 3 s per request; breaker; 1-min alarm |
| Automatic failover | ALB + ECS | ALB, RDS, Redis, MSK, ECS | RDS Multi-AZ + Proxy (not for partitions) |
| Manual step | none | zonal shift only for gray failures | none |
| Back to normal | 1.5 – 2 min | 1 – 5 min (write outage ≤ 40 s) | failover ≈ 40 s; partition = its duration |
| RPO | 0 | 0 (cache ≤ 1 s, rebuildable) | 0 |
| User impact | ≈ 31 retried checkouts | regional, writes paused ≤ 40 s, p95 1.54 s | checkout and cancel paused; reads and tracking work |
| Prototype on Floci (measured) | 25 failed first attempts in 78 s, 25/25 recovered; DLQ + redrive; backlog drained in 55 s | 4 × 503 in 2.0 s, 4/4 recovered (no physical AZ) | 347 × 503 in 178.2 s, 347/347 recovered |
| Lost / duplicated orders on Floci | 0 / 0 | 0 / 0 | 0 / 0 |

### 4.5 Error-budget check against the Delivery 1 SLA

The SLA allows **43.8 min/month** of downtime of the core ordering path (NFR-11). Expected monthly consumption, expressed as equivalent full-outage minutes (a regional event is weighted by the Region's traffic share, 0.25 on average). Frequencies are team assumptions, stated so they can be challenged.

| Failure mode | Assumed frequency | Delivery 3 design | Delivery 4 design |
|---|---|---|---|
| A — task failure on the checkout path | 10 per month in 2-task-floor Regions | 90 s at ρ > 1 × 0.30 share × 10 ≈ **4.5 min** | 10 s × 1/3 × 0.30 × 10 ≈ **0.2 min** |
| B — AZ loss | 1 per Region per year (one every 3 months overall) | 15 min degraded/saturated × 0.25 ÷ 3 ≈ **1.25 min** | 2 min × 0.25 ÷ 3 ≈ **0.17 min** |
| C — RDS failover (maintenance + unplanned) | 2 per month × 3 checkout clusters × 4 Regions = 24 | 24 × 120 s × 0.25 ≈ **12 min** | 24 × 40 s × 0.25 ≈ **4 min** |
| **Total** | | **≈ 17.8 min (41 % of budget)** | **≈ 4.4 min (10 % of budget)** |

With a Single-AZ database the same model is dominated by instance replacement or point-in-time restore (tens of minutes per event), which would exceed the budget with one or two events per month; Multi-AZ is therefore mandatory, not optional. The Delivery 4 changes buy back ≈ 13 min/month of error budget for $2,636/month — budget that remains available for deployments, regional events (RTO ≤ 15 min, NFR-12) and unknown failure modes.

## 5. Revised Software Architecture

### 5.1 Updated service definitions

| Service | Change | Origin |
|---|---|---|
| **S-01 API Gateway** | Does **not** retry non-idempotent requests; maps `DatabaseUnavailable`/circuit-open to `503` + `Retry-After`; enforces `Idempotency-Key` presence on `POST /v1/orders`, `/cancel` and `/refund` | ADR-12, ADR-14, prototype |
| **S-06 Order** | `POST /v1/orders` requires `Idempotency-Key`; order id = `uuid5(key)`; responses 201 / 201-replay / 402 / 409 / 503; checks database availability **before** calling `Authorize`; consumes `merchant.events` idempotently (`processed_events`) and tolerates out-of-order delivery (an `Accepted` that arrives before `Transmitted` implies the transmission); writes `OrderConfirmed`/`OrderCancelled` through the outbox; immediate publish + scheduled relay | ADR-12 – ADR-14, ADR-18, tests |
| **S-07 Payment** | `Authorize` is idempotent per key (same key → same intent). **New responsibility:** a reconciliation sweeper voids authorizations that have no committed order after 15 min (closes the window in which checkout authorizes and the commit then fails) | Finding F2 |
| **S-08 Merchant Integration** | Records each transmission with a conditional write keyed by `order_id`; on redelivery re-emits the stored outcome with the **same event ids** instead of calling the POS again; partial batch failure reporting; DLQ + redrive runbook | ADR-18, prototype |
| **S-13 Tracking** | Documented as the read path that survives order-database outages (Scenario C) | Resilience analysis |
| All services | Separate `/live` (process only) from `/ready` (dependencies); dependency failures handled by per-dependency circuit breakers, not by health checks | ADR-16 |

### 5.2 Updated data architecture

The prototype confirmed the Delivery 2 relational model of S-06 and made three supporting tables explicit (`prototype/src/order_service/schema.sql`):

| Table / store | Key | Purpose | Retention |
|---|---|---|---|
| `idempotency_keys` | `idem_key` | Request hash, order id, stored response; inserted **first** in the checkout transaction so a concurrent duplicate blocks and then replays | 7 days (pruned) |
| `outbox` | `id`, unique `event_id`; partial index on unpublished rows | ADR-05 with `published_at`; relay uses `FOR UPDATE SKIP LOCKED` so several relays never send the same batch concurrently | pruned 7 days after publication |
| `processed_events` | `event_id` | Idempotent consumer of S-06 | 14 days (SQS retention) |
| `order_state_history` | `id`, `(order_id, id)` | Every transition with the causing `event_id` | with the order (7 years) |
| DynamoDB `merchant_transmissions` (S-08) | `order_id` | Transmission outcome; conditional put | TTL 7 days |

**Event envelope (all producers).** `event_id` is a deterministic `uuid5(aggregate, type, version)`, plus `event_type`, `aggregate_id`, `sequence`, `occurred_at`, `schema_version`, `producer`, `payload`. Deterministic ids are what make redelivery, relay republishing and S-08 re-emission harmless.

**Consistency.** The checkout transaction is the single place where the order, its idempotency record and its first event become durable together; NFR-13's "no double charge" is now enforced at three layers: deterministic intent id per key (S-07), unique idempotency key (S-06) and the reconciliation sweeper.

### 5.3 Updated communication patterns

- **Synchronous checkout chain unchanged** (C2 → C3 → C4 → C5, then commit), with one addition: a database liveness check before C5, and a fail-fast 503 instead of waiting on timeouts when the circuit is open.
- **Asynchronous events are at-least-once and may arrive out of order** even on per-aggregate ordered transports (relay republishing, DLQ redrive). Consumers must be idempotent **and** state-machine safe: apply a transition only from an allowed state, ignore stale ones, and accept implied intermediate states.
- **Client ↔ platform retry contract**: retries only with the same `Idempotency-Key`; exponential backoff 0.5 – 8 s with jitter; honour `Retry-After`; give up after 4 minutes with a "not charged" message.
- **Events go only to the consumers that need them** (F9): `OrderCreated` to the merchant work queue, terminal order events (`OrderConfirmed`, `OrderCancelled`) to `order.events` — an SQS queue in the slice, the MSK topic of Delivery 3 in production.
- **Queue consumers** report partial batch failures; every queue has a DLQ after 5 receives, an alarm on the first DLQ message and a redrive runbook (`aws sqs start-message-move-task`).

### 5.4 New Architecture Decision Records

ADR-01 – ADR-10 from Delivery 2 remain valid. The following ADRs record decisions made during implementation and the resilience analysis.

#### ADR-11 — Validate the architecture with a serverless slice built for AWS Academy (executed on Floci)

- **Decision.** Implement the place-order slice with API Gateway, Lambda, RDS PostgreSQL, SQS and DynamoDB, provisioned with Terraform; keep ECS on Fargate as the production compute.
- **Context.** Delivery 4 requires a reproducible slice within Learner Lab limits (LabRole only, small RDS classes, ~4-hour sessions, limited budget).
- **Alternatives.** (a) Fargate + ALB slice identical to production; (b) CDK, as in the course guides; (c) Lambda + Terraform (chosen).
- **Rationale.** (c) has no image registry, load balancer or role creation, deploys in ≈ 10 minutes and still validates every contract of the slice (transaction, outbox, queue, worker, idempotency, failure handling).
- **Trade-offs.** Compute-level behaviour (task replacement, ALB health checks) is analysed rather than measured; Lambda's cold starts are not representative of Fargate latency.
- **Consequences.** The service code is runtime-agnostic (plain handlers + data layer) and can be wrapped in a container for Fargate without changes to the domain logic.
- **Amendment (evidence campaign).** The campaign was executed on **Floci**, an open-source AWS emulator, by pointing the same Terraform at its endpoint (`aws_endpoint`, `db_ssl` variables; `prototype/floci/`). *Alternatives:* wait for a Learner Lab run; rely on the in-process emulator of Appendix A. *Rationale:* Floci runs the deployed artefacts (Lambda containers, PostgreSQL 16, SQS mappings and DLQs, EventBridge schedule, CloudWatch alarms), so every functional claim of the drills is checked on the real deployment unit, repeatably and at no cost. *Trade-off:* no physical AZs, Multi-AZ failover, RDS Proxy or AWS network latency — those numbers stay model estimates and are labelled as such. The AWS Academy path is unchanged (`./run_all.sh`).

#### ADR-12 — Mandatory idempotency keys and deterministic identifiers on money-moving commands

- **Decision.** Checkout, cancel and refund require an `Idempotency-Key`; the order id and the payment intent are derived from it; the key is stored in the same transaction as the order.
- **Context.** Any retry — client, network or crash between commit and reply — could otherwise create a second order or charge (NFR-13). The prototype's crash-after-commit test reproduces exactly that window.
- **Alternatives.** (a) Server-generated ids and best-effort duplicate detection; (b) idempotency only at the payment processor; (c) end-to-end keys (chosen).
- **Rationale.** Only (c) makes retries safe at every hop, which is the foundation of the failure handling in Scenarios A and C.
- **Trade-offs.** Clients must generate and persist keys; the key table grows (pruned after 7 days).
- **Consequences.** Retries become the universal recovery mechanism; duplicate detection is testable with the admin `verify` action.

#### ADR-13 — Outbox with immediate publish and a scheduled relay

- **Decision.** After commit, S-06 publishes the outbox rows it just wrote and marks them; a relay scheduled every minute publishes whatever remains (`FOR UPDATE SKIP LOCKED`).
- **Context.** ADR-05 chose the outbox but not how rows are relayed. A relay-only design adds polling delay to every order; publish-only is a dual write.
- **Alternatives.** (a) Relay only (polling); (b) change data capture; (c) immediate publish + relay (chosen).
- **Rationale.** Normal path latency equals one SQS call; the relay bounds the worst-case delay to ≈ 60 s and needs no extra infrastructure.
- **Trade-offs.** A message can be sent twice (published, then the mark fails); absorbed by deterministic event ids.
- **Consequences.** `OutboxPending` and `OutboxOldestAgeSeconds` are first-class metrics with an alarm.

#### ADR-14 — Fail fast on database unavailability; retry at the client with the same key

- **Decision.** When the order store is unreachable, S-06 rejects writes with `503` + `Retry-After` (circuit breaker after 5 failures/10 s), checks availability before authorizing payment, and relies on idempotent client retries.
- **Context.** Scenario C: 2 – 5 minutes without the primary. Waiting on timeouts exhausts threads; accepting orders without durability violates NFR-12.
- **Alternatives.** (a) Queue checkout requests and process them later; (b) hold requests until the database returns; (c) fail fast + idempotent retry (chosen).
- **Rationale.** (a) would confirm orders whose payment and saga state are not durable and would surprise users with late failures; (b) multiplies latency and resource use. (c) is explicit, bounded and loss-free.
- **Trade-offs.** Checkout is unavailable for the failover duration; users of older app versions without automatic retry see an error.
- **Consequences.** Reads must not depend on the same primary (S-13 view, replica); error budget accounting in §4.5.

#### ADR-15 — AZ-balanced static stability for the core ordering path

- **Decision.** Every core service (S-01, S-03 – S-13) runs `k` tasks in each of the three AZs of a Region, with `k = max(1, ⌈regional load ÷ (2 × capacity per task × 0.9)⌉)`; S-02, S-14 and S-15 keep the Delivery 3 rule.
- **Context.** With Delivery 3's rule (70 % target, floor 2 per Region) the loss of one task at peak leaves S-01, S-06 and S-12 at ρ 1.0 – 1.075 in Regions with a 2-task floor, and the loss of one AZ leaves S-01, S-05, S-06, S-10, S-11, S-12 and S-13 at ρ 1.002 – 1.20 (S-04 at 0.99) until auto scaling reacts — and auto scaling depends on launching capacity during the very event that removed it.
- **Alternatives.** (a) Rely on auto scaling; (b) global 50 % target; (c) AZ-balanced sizing with ≤ 90 % after losing one AZ (chosen).
- **Rationale.** (c) needs no control-plane action during an AZ event, keeps normal utilisation ≤ 60 % and costs less than (b).
- **Trade-offs.** +46 tasks at average load (+$1,523/month), +282 at 20× peak.
- **Consequences.** Task counts are multiples of 3 per Region; ECS AZ rebalancing is enabled; scaling policies step by 3 tasks.

#### ADR-16 — Separate liveness from readiness; handle dependency failures with circuit breakers

- **Decision.** Load balancers and ECS use `/live` (process health only); `/ready` reports dependencies for dashboards and deployments but never removes all tasks at once.
- **Context.** Delivery 3 defined internal ALB readiness including DB/broker checks. In Scenario C that marks every S-06 task unhealthy simultaneously, so read-only and cached operations also fail.
- **Alternatives.** (a) Dependency-aware health checks (D3); (b) liveness only, plus per-dependency circuit breakers (chosen).
- **Rationale.** A dependency outage is not an instance failure; replacing healthy tasks cannot fix it.
- **Trade-offs.** A task with a broken local dependency configuration is detected by error-rate alarms rather than by the load balancer.
- **Consequences.** Health check interval reduced to 5 s × 2 (cheap because `/live` has no dependencies).

#### ADR-17 — RDS Proxy for every PostgreSQL cluster; Aurora deferred

- **Decision.** Put RDS Proxy in front of all six service clusters per Region (Delivery 3: Order and Payment only).
- **Context.** Scenario C and B depend on how fast clients reach the new primary; Lambda and auto-scaled tasks also create connection storms after a failover.
- **Alternatives.** (a) Direct connections with low DNS TTL; (b) RDS Proxy (chosen); (c) Aurora PostgreSQL.
- **Rationale.** (b) preserves connections, bypasses DNS caching and pools connections for $526/month initially; (c) is a larger migration with ≈ 20 % higher instance cost for an improvement that the error budget does not need today.
- **Trade-offs.** One more component in the data path (multi-AZ by design); Proxy cost scales with vCPUs (+$8,410 at 20×).
- **Consequences.** Re-evaluate Aurora at 20× when 96 shards make failover frequency and migration economics different.

#### ADR-18 — Partial batch failures, DLQs and redrive for every queue consumer

- **Decision.** All SQS consumers report per-message failures, use `maxReceiveCount = 5` to a DLQ, alarm on the first DLQ message, and are redriven with `start-message-move-task` after the fix; consumers deduplicate by event id.
- **Context.** Drill A2: a failing worker must not block the queue nor lose messages; without partial failures one poison message forces a whole batch to retry.
- **Alternatives.** (a) Whole-batch retry; (b) catch-and-drop with logging; (c) partial failures + DLQ + redrive (chosen).
- **Rationale.** (c) is the only option that is loss-free and keeps healthy messages flowing.
- **Trade-offs.** DLQ handling needs an on-call runbook.
- **Consequences.** "No message is ever dropped" becomes a testable property (A2 evidence).

## 6. Revised Cloud Architecture

### 6.1 Updated infrastructure diagram

Figure 1 of Delivery 3 (four regional cells) remains the global view. Figure 2 shows one regional cell after the Delivery 4 changes (orange).

![Figure 2. Revised regional cell — changes from Delivery 4 in orange](../diagrams/regional_cell_v2.svg)

### 6.2 Updated compute sizing

The sizing method of Delivery 3 (`N = max(floor, ⌈load ÷ (capacity × 0.7)⌉)` per Region, summed over four Regions) is reproduced exactly by `delivery_4/cost/final_model.py` (same 118/164/818/2,060 tasks and $4,872/$49,740 Fargate cost) and then revised by ADR-15 for core services.

| ID | Service | Path | Avg tasks D3 → D4 | Peak D3 → D4 | 20× avg D3 → D4 | 20× peak D3 → D4 | Worst ρ after losing one AZ at peak, D3 → D4 |
|---|---|---|---:|---:|---:|---:|---:|
| S-01 | API Gateway | core | 8 → 12 | 13 → 18 | 87 → 111 | 207 → 240 | **1.075 → 0.806** |
| S-02 | Real-time Gateway | non-core | 12 | 24 | 200 | 417 | 1.087 (clients reconnect; polling fallback) |
| S-03 | Identity & Account | core | 8 → 12 | 8 → 12 | 8 → 12 | 14 → 21 | 0.188 → 0.094 |
| S-04 | Merchant Catalog | core | 8 → 12 | 8 → 12 | 24 → 30 | 65 → 78 | 0.99 → 0.495 |
| S-05 | Search & Discovery | core | 8 → 12 | 11 → 15 | 64 → 78 | 150 → 177 | **1.17 → 0.78** |
| S-06 | Order | core | 8 → 12 | 9 → 12 | 44 → 54 | 100 → 120 | **1.04 → 0.78** |
| S-07 | Payment | core | 8 → 12 | 8 → 12 | 14 → 21 | 40 → 51 | 0.623 → 0.311 |
| S-08 | Merchant Integration | core | 8 → 12 | 8 → 12 | 24 → 30 | 60 → 75 | 0.936 → 0.468 |
| S-09 | Dasher | core | 8 → 12 | 8 → 12 | 14 → 21 | 31 → 42 | 0.472 → 0.236 |
| S-10 | Location | core | 8 → 12 | 9 → 12 | 54 → 72 | 117 → 138 | **1.20 → 0.90** |
| S-11 | Dispatch | core | 9 → 12 | 17 → 21 | 100 → 120 | 287 → 339 | **1.125 → 0.75** |
| S-12 | Route & ETA | core | 9 → 12 | 17 → 21 | 93 → 111 | 287 → 339 | **1.125 → 0.75** |
| S-13 | Tracking | core | 8 → 12 | 9 → 12 | 34 → 42 | 97 → 117 | **1.002 → 0.751** |
| S-14 | Notification | non-core | 4 | 5 | 18 | 50 | single task per Region: events wait in the queue |
| S-15 | Analytics Ingestion | non-core | 4 | 10 | 40 | 138 | single task per Region: consumer lag, no data loss |
| | **Total** | | **118 → 164** | **164 → 210** | **818 → 960** | **2,060 → 2,342** | |

Other compute changes: health check 5 s × 2 on `/live`; ECS AZ rebalancing on; scaling steps of 3 tasks for core services; container health check on `/live`. The prototype did not reveal over-provisioning that would justify reducing any Delivery 3 per-task capacity assumption; those assumptions must be re-measured on Fargate with the load-test client before production (§9).

### 6.3 Updated networking design

| Gap found | Change |
|---|---|
| Error window of 20 s per failed target (10 s × 2) | 5 s × 2 on dependency-free `/live` (ADR-16) |
| Task placement could leave one AZ without a task of a service (floor 2 in 3 AZs) | Floor 3 and multiples of 3 per Region (ADR-15) |
| Gray AZ failures are not caught by health checks | Zonal shift with Application Recovery Controller in the runbook; cross-zone load balancing stays enabled |
| Interface endpoints and NAT per AZ | Kept: one NAT Gateway per AZ (12 total) and endpoint ENIs in all three AZs, so losing an AZ never removes egress for the others |
| Security groups are stateful (observed while designing the partition drill) | Network isolation procedures must reset connections; documented in the runbook |
| Only functions that need RDS belong in the VPC | Prototype pattern kept for future Lambda helpers: S-08-like workers outside the VPC need no ENIs or endpoints |

### 6.4 Updated data infrastructure

| Store | Delivery 3 | Delivery 4 | RTO / RPO after the change |
|---|---|---|---|
| RDS PostgreSQL (6 clusters/Region) | Multi-AZ; Proxy on Order and Payment | Multi-AZ; **Proxy on all six**; event subscriptions for failover → SNS | failover ≈ 40 s client-perceived (est.) / RPO 0 |
| RDS read replicas (Order, Catalog) | 1/Region | Serve order history during primary-only outages | stale by replication lag |
| OpenSearch | 2 `m6g.large.search` nodes/Region | **3 nodes, zone awareness 3 AZs** | survives one AZ without manual action |
| ElastiCache Redis | primary + replica | Multi-AZ automatic failover explicitly enabled | cache; RPO ≈ 1 s acceptable |
| DynamoDB, S3, SQS, Timestream | regional | unchanged; DLQ alarms and redrive runbook for every queue | RPO 0 |
| Backups | AWS Backup daily, PITR 35 d | unchanged; restore drill added to the runbook (Single-AZ lab finding) | regional DR RTO ≤ 15 min |

## 7. Final Quantitative Analysis

**Method.** Request rates come from Delivery 1. Task counts and utilisations come from `final_model.py`, which evaluates every service in every Region; for failure scenarios it removes one task (A) or the tasks of the busiest AZ, `⌈N/3⌉` per Region and service (B). Checkout p95 is estimated as the Delivery 2 per-hop p95 budgets — 1,000 ms for C5 *Authorize* (external processor, load-independent) plus 200 ms for C2 + C3 + C4 and the S-06 transaction — with the in-platform part inflated by queueing as `200 × (1 − ρ₀) ÷ (1 − ρ)`, where ρ is the highest utilisation on the checkout path (S-01, S-04, S-06, S-07, S-12) and ρ₀ = 0.475 the normal-load value. Adding per-hop p95s is conservative, so the estimates are upper bounds; the prototype load test (Evidence 2) measures the real distribution of the slice.

| Scenario | Req/hour | Instance count (Fargate tasks) | Capacity during the failure window | Checkout-path max ρ | Est. p95 checkout latency | Estimated user impact |
|---|---:|---:|---|---:|---:|---|
| Normal load | 21.7 M | 164 (D3: 118) | 100 % | 0.475 | **1,200 ms** | none |
| Peak load | 51.6 M | 210 (D3: 164) | 100 % | 0.537 | **1,227 ms** | none |
| 20× growth, average | 434 M | 960 (D3: 818) | 100 % | 0.594 | **1,258 ms** | none (requires sharding, RDS Proxy, quotas of D3 §9) |
| 20× growth, peak | 1.032 B | 2,342 (D3: 2,060) | 100 % | 0.600 | **1,262 ms** | none |
| Instance failure (A), at peak | 51.6 M | 209 of 210 for 1.5 – 2 min | 99.5 % overall; 2/3 of S-06 in the affected Region | 0.780 | **1,477 ms** | ≈ 31 checkouts retried once; no loss (D3: ρ 1.075, saturated) |
| AZ failure (B), at peak | 51.6 M | 134 of 210 (64 %) for 1 – 5 min | 2/3 of every regional service; RDS writes paused ≤ 40 s | 0.806 | **1,542 ms** | one Region: writes paused ≤ 40 s, p95 above target for ≈ 5 min (D3: ρ 1.125, saturated) |
| DB failure (C), at peak | 51.6 M | 210 (compute unaffected) | 0 % checkout/cancel writes in the affected cluster for ≈ 40 s (failover) to 2 – 5 min (partition); reads 100 % | — | **n/a** — 503; retried checkouts complete in failover time + backoff (≈ 40 – 50 s) | ≈ 380 (40 s) to 2,800 (5 min) checkouts delayed in us-east-1; 0 lost |

The prototype adds measured rows from the Floci run. They validate behaviour, not AWS performance (§3.2), so they sit beside the model rather than replacing it:

| Prototype measurement (Floci) | Requests | Errors on first attempt | Recovered by retry (same key) | Orders lost / duplicated | Checkout p50 / p95 |
|---|---:|---|---:|---|---|
| Load, 8 concurrent clients | 300 | 0 | — | 0 / 0 | 178 / 248 ms (p99 4.57 s: cold starts) |
| A1 — crash after commit + hang, 78 s | 240 | 22 × 500, 3 client timeouts | 25 / 25 | 0 / 0 | 182 / 7,733 ms (hung invocations) |
| B — subnet evacuation + database reboot | 839 | 4 × 503 (2.0 s) | 4 / 4 | 0 / 0 | 175 / 198 ms |
| C — reboot + 180 s partition | 1,020 | 347 × 503 (178.2 s) | 347 / 347 | 0 / 0 | 175 / 198 ms |

## 8. Final Cost Breakdown

Same method and unit prices as Delivery 3 (us-east-1 on-demand, 730 h/month, accessed 2026-11-22); new unit prices accessed 2026-11-30: RDS Proxy **$0.015 per vCPU-hour** (2-vCPU minimum) [7], OpenSearch `m6g.large.search` **$0.128/hour** [8], CloudWatch Synthetics **$0.0012 per canary run** and alarms **$0.10/month** [9]. Machine-readable files: `cost/cost_model_final.csv`, `cost/resilience_cost_delta.csv`, `cost/capacity_model_final.csv`, `cost/scenario_analysis.csv`.

### 8.1 Final monthly cost

| Category | Initial D3 | **Initial final** | 20× D3 | **20× final** |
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

### 8.2 Cost of resilience

| Item | Initial ($/month) | 20× ($/month) | Formula | Status |
|---|---:|---:|---|---|
| AZ-balanced static stability (ADR-15) | 1,523 | 6,814 | ΔFargate tasks × (vCPU × $0.04048 + GB × $0.004445) × 730, D3 peak weighting | added |
| RDS Proxy on every writer (ADR-17) | 526 | 8,410 | 24 × 2 vCPU / 96 × 8 vCPU × $0.015 × 730 | added |
| Third OpenSearch node per Region | 374 | 374 | 4 × $0.128 × 730 | added |
| Synthetics canary (1/min/Region) + 40 alarms | 214 | 214 | 4 × 43,800 runs × $0.0012 + 40 × $0.10 | added |
| **Delta introduced in Delivery 4** | **2,636 (+4.1 %)** | **15,810 (+1.4 %)** | | |
| RDS Multi-AZ premium over Single-AZ | 3,084 | 49,336 | 24 × $0.176 / 96 × $0.704 × 730 (half of the Multi-AZ price) | kept from D3 |
| **All resilience spend shown above** | **5,720 (8.5 % of final)** | **65,146 (5.8 % of final)** | | |

The assignment's rule of thumb — "Multi-AZ adds 2× the instance cost" — is visible in the last line: the standby doubles the RDS instance bill, $3,084/month today and $49,336 at 20×. It is the single most expensive resilience feature and also the one without which NFR-12 cannot be met.

### 8.3 Justification against the SLA

| Improvement | Cost (initial) | Error budget protected (§4.5) | Verdict |
|---|---:|---|---|
| Multi-AZ RDS | $3,084 | Without it one AZ or host failure costs tens of minutes and violates RPO = 0 | **Mandatory** |
| RDS Proxy everywhere | $526 | ≈ 8 min/month (C: 12 → 4 min) | **Adopt** — best ratio |
| Static stability | $1,523 | ≈ 5.4 min/month (A + B), and removes reliance on scale-out during AZ events | **Adopt** |
| OpenSearch 3rd node | $374 | Removes a manual recovery path for search during B | **Adopt** |
| Synthetics + alarms | $214 | Cuts detection of silent failures from user reports to ≤ 1 min | **Adopt** |
| Aurora PostgreSQL | ≈ +20 % RDS instance cost + migration | ≈ 2 – 3 min/month more | **Deferred** to the 20× sharding project |
| Active-passive second database Region per cell | ≈ +100 % RDS | Regional events already covered by four active cells | **Rejected** |

## 9. Lessons Learned

**What the implementation revealed that the design did not show.**

- **F1 — The outbox only works if publication is retried.** Writing the event in the same transaction (ADR-05) was correct, but the prototype's crash-after-commit test showed the order sitting in the outbox until something published it. The design now specifies the relay (ADR-13) and alarms on its backlog.
- **F2 — Authorize-then-commit leaves orphan authorizations.** If the commit fails after `Authorize` succeeds, the customer holds an authorization for an order that does not exist. The fix is threefold: check the database before authorizing, make authorization idempotent per key, and sweep orphan authorizations in S-07 (§5.1).
- **F3 — Two messages for one order arrive in any order.** The worker emits `OrderTransmitted` and then `MerchantOrderAccepted`; a standard queue may deliver them reversed or twice. The state machine had to accept implied transitions and ignore stale ones; the test suite delivers them reversed and duplicated on purpose.
- **F4 — Health checks that include the database turn a write outage into a total outage** (ADR-16). This was not visible in Delivery 3's operations table and only appeared when walking through Scenario C step by step.
- **F5 — "Two tasks per Region" is not high availability in three AZs.** Evaluating the capacity model per Region, per AZ and per failure showed saturation in seven core services after an AZ loss and in three after a single task loss (ADR-15).
- **F6 — Deterministic identifiers are the cheapest resilience mechanism.** Order ids, payment intents and event ids derived from stable inputs made every retry, redelivery and redrive harmless.
- **F7 — Lab constraints shape the prototype more than the architecture does.** `LabRole` ruled out CDK; the absence of NAT forced an SQS interface endpoint; Single-AZ RDS made the Scenario B gap concrete; connection limits of a `db.t3.micro` required capping consumer concurrency — the same reason production needs RDS Proxy.
- **F8 — Small modelling errors propagate.** Delivery 3 designed RDS Proxy for two clusters but did not cost it, and `cost_model.csv` contained unquoted commas that break CSV parsers; both are fixed in the Delivery 4 files.

**What running the deployed slice on an emulator added (Floci, §3.2).**

- **F9 — Events must be routed to the consumers that need them.** The slice published every outbox event to the merchant queue, so under load half of S-08's messages were `OrderConfirmed`/`OrderCancelled` events that it acknowledges and ignores — doubling the queue work in front of the one event that matters. The code now routes by event type (`OrderCreated` → merchant queue; terminal events → `order-events` queue, the stand-in for the D3 `order.events` topic); re-measured in the first run (`run1_linux/06_load_test_after_f9.md`): the merchant queue carried only `OrderCreated`, the terminal events landed on `order-events`, and async completion p95 fell from 57.4 s to 50.1 s; the second run, with the routing in place from the start, ended with all 4,310 terminal events on `order-events` and an empty merchant queue (Evidence 0). The tests were updated to assert the routing.
- **F10 — Convergence after a burst is backlog ÷ consumer throughput, and timeouts must leave room for a cold start.** At the emulator's 5 messages/s a 300-order burst needs ≈ 60 s to be transmitted to merchants (async completion p95 57 s before F9; 48 – 50 s with it, in two runs) although checkout stayed at p95 ≈ 0.2 s and nothing was lost: the queue protects checkout but cannot shorten convergence. NFR-08's 5 s convergence therefore depends on sizing S-08's consumer concurrency for the peak burst and alarming on queue age — the `merchant-queue-age` alarm, which is now part of the operations runbook. In the same spirit, A1 showed a client giving up (12 s) on requests whose function timed out (10 s) and had to be replaced: each hop's timeout must undercut its caller's by more than a cold start.
- **F11 — Instrumentation must be verified where it runs.** In the first run the drills behaved correctly but only the SQS-based DLQ alarm fired on the emulator, because Floci derives no metrics from Lambda or EMF logs; the logs were the reliable signal (one `database_unavailable` event per rejected checkout). On AWS the metric alarms are the primary detector; a log-metric filter on `database_unavailable` with its own alarm was added to the Terraform as a second, independent signal. In the second run that alarm (`dd-proto-db-unavailable-logs`) went to `ALARM` in **every** database drill — 4 transitions for B and C executed twice — while the EMF-based `db-unavailable` alarm stayed `OK` (Evidence 0).

**What we would design differently.** We would have (1) defined the client retry and idempotency contract in Delivery 2 rather than discovering its importance in Delivery 4; (2) sized for static stability from Delivery 3 onward, using per-AZ arithmetic instead of global utilisation; (3) specified failure behaviour per endpoint (which operations degrade, which fail fast) as part of each service definition; and (4) built the prototype earlier, because a 500-line slice surfaced more design issues (F1 – F4) than any review of the documents.

## 10. Conclusions

**Does the proposed architecture hold under the specified workload and failure conditions? Yes, with the Delivery 4 revisions.**

- **Workload.** Normal (21.7 M req/h), peak (51.6 M req/h) and 20× (434 M req/h average, 1.032 B at peak) are served by 164, 210, 960 and 2,342 Fargate tasks with checkout-path utilisation ≤ 0.60 and an estimated checkout p95 of 1.20 – 1.26 s, inside NFR-07's 1.5 s. Growth beyond that depends on the Delivery 3 data measures (sharding by `order_id`/`intent_id`, RDS Proxy, partition salting, quotas).
- **Instance failure (A).** Detected in ≤ 10 s, repaired automatically in ≈ 2 min, no data loss, ≈ 31 retried checkouts per event; p95 stays below 1.5 s.
- **AZ failure (B).** All core-path components fail over automatically; RPO = 0 for every durable store; writes pause ≤ 40 s (estimate with Proxy) in one Region; the remaining capacity runs at ρ ≤ 0.81 with p95 ≈ 1.54 s for a few minutes — the only excursion above the latency target, and a short one.
- **Database outage (C).** Writes are rejected explicitly and recovered by idempotent retries; RPO = 0; reads, tracking and dispatch continue. A 2 – 5 minute partition is survivable but is the largest single consumer of the error budget, which is why RDS Proxy and the fail-fast contract were adopted.
- **SLA.** The expected downtime of the ordering path falls from ≈ 17.8 to ≈ 4.4 min/month against a 43.8-min budget, for an additional $2,636/month (+4.1 %) initially and $15,810/month (+1.4 %) at 20×. The final estimate is **$67,437/month** initially and **$1,121,644/month** at 20×.
- **Validation.** The vertical slice was deployed with its Terraform and exercised end to end on the Floci emulator in two runs (a Linux sandbox and a Windows laptop): in the second, 4,310 orders across a load run and the three drills, 376 failed first attempts all recovered with the same key, **0 lost orders and 0 duplicate payment intents**. Its automated tests and drills turn the central claims of the design — no lost orders, no double charges, explicit failure — into checks that anyone in the team can run and defend; the latency and failover-duration figures remain model estimates until the same scripts run in AWS.

## 11. Repository and Reproducibility

```
.
├── README.md                      # project summary and all instructions
├── delivery_1/ … delivery_3/      # assignment, groupN_deliveryN.pdf, src/, diagrams/
├── delivery_4/
│   ├── group2_delivery4.pdf       # this report
│   ├── src/group2_delivery4.md    # report source
│   ├── diagrams/                  # prototype_slice, regional_cell_v2 (.dot + .svg)
│   ├── cost/                      # final_model.py + 4 CSV outputs
│   └── evidence/                  # floci/ = emulator run used in this report; local/ = tests
├── prototype/                     # infrastructure/ src/ client/ chaos/ tests/
│   ├── setup.sh · teardown.sh · run_all.sh
│   ├── floci/                     # emulator kit: docker-compose.yml, run_floci.sh, README.md
│   └── README.md                  # step-by-step AWS Academy instructions
├── tools/                         # Markdown + Graphviz → PDF build
└── .github/workflows/prototype-ci.yml
```

Reproduction on Floci (no AWS account): `docker compose -f prototype/floci/docker-compose.yml up -d` → `cd prototype && ./floci/run_floci.sh` (deploy, demo, load test, drills A – C; ≈ 40 min; step-by-step guide for Windows and Linux in `prototype/README.md`) → `cd ../tools && npm run build -- delivery_4`. Reproduction in AWS Academy: start the Learner Lab → `cd prototype && ./setup.sh` → `python3 client/demo_flow.py` → `python3 client/load_test.py` → `./chaos/collect_evidence.sh` → `./chaos/scenario_a.sh`, `scenario_b.sh`, `scenario_c.sh --hold 180` → `./teardown.sh` → `cd ../tools && npm run build -- delivery_4`. The final commit is tagged `v1.0-final`.

## 12. References

[1] Team 2, *DoorDash — Requirements & Workload Specification*, Delivery 1, 2026.  
[2] Team 2, *DoorDash — Software Architecture Document*, Delivery 2, 2026.  
[3] Team 2, *DoorDash — Cloud Architecture & Capacity Plan*, Delivery 3, 2026.  
[4] C. A. Sierra, *Cloud Computing — Delivery No. 4: Prototype, Resilience & Final Architecture*, Universidad Distrital Francisco José de Caldas, 2026.  
[5] Amazon Web Services, "Failing over a Multi-AZ DB instance for Amazon RDS," *Amazon RDS User Guide*, https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/Concepts.MultiAZ.Failover.html, accessed 2026-11-30.  
[6] Amazon Web Services, "Amazon RDS Proxy," https://aws.amazon.com/rds/proxy/, accessed 2026-11-30.  
[7] Amazon Web Services, "Amazon RDS Proxy pricing," https://aws.amazon.com/rds/proxy/pricing/, accessed 2026-11-30 (US East rate cross-checked with the AWS Pricing Calculator).  
[8] Amazon Web Services, "Amazon OpenSearch Service pricing," https://aws.amazon.com/opensearch-service/pricing/, accessed 2026-11-30.  
[9] Amazon Web Services, "Amazon CloudWatch pricing," https://aws.amazon.com/cloudwatch/pricing/, accessed 2026-11-30.  
[10] C. A. Sierra, course guide 6, *Resilient Web Application* (self-healing, database failover and fault-injection tests), Cloud Computing 2026-III.  
[11] Amazon Web Services, "Using AWS Lambda with Amazon SQS — reporting batch item failures," *AWS Lambda Developer Guide*, https://docs.aws.amazon.com/lambda/latest/dg/with-sqs.html, accessed 2026-11-30.  
[12] C. Richardson, "Pattern: Transactional outbox" and "Pattern: Saga," https://microservices.io, accessed 2026-11-30.  
[13] Floci, *Floci — local AWS emulator* (version 2.6.0, MIT licence), https://floci.io/aws/ and https://github.com/floci-io/floci, accessed 2026-12-03.

## Appendix A. Local verification results

#### A.1 Automated tests (`python -m pytest -v tests`)

```text
<!-- INCLUDE ../evidence/local/pytest.txt -->
```

#### A.2 Local emulation of the request flow

The emulator (`prototype/tests/local_stack.py`) runs the real handlers behind an HTTP server with PostgreSQL 16, moto-emulated SQS/DynamoDB and background threads acting as the Lambda pollers and the EventBridge schedule. It serialises handler calls (one "execution environment"), so its latencies say nothing about AWS performance; only the functional outcomes matter.

<!-- INCLUDE ../evidence/local/01_end_to_end.md -->

#### A.3 Local emulation of Scenario C (PostgreSQL stopped for 30 s)

<!-- INCLUDE ../evidence/local/local_scenario_c_probe.md -->
