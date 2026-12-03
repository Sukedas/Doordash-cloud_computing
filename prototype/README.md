# Prototype — "Place order" vertical slice on AWS Academy or the Floci emulator (Delivery 4)

Team 2 · DoorDash · Cloud Computing 2026-III

This folder implements the minimum vertical slice required by Delivery 4, centred on the most
critical workflow of the platform: **placing an order** (UC-02, FR-04/FR-05/FR-07, NFR-07, NFR-12, NFR-13).

```
Client ──HTTPS──► Amazon API Gateway (HTTP API)               S-01 edge, throttling
                     │  POST /v1/orders · GET /v1/orders/{id} · GET /health
                     ▼
              Lambda  dd-proto-order-api  (in VPC, 2 AZs)       S-06 Order Service
                     │ 1 transaction: idempotency key + order + items + history + OUTBOX row
                     ├──────────► Amazon RDS for PostgreSQL 16   S-06 database (encrypted, private subnets)
                     │ best-effort publish (relay Lambda retries every minute)
                     ├──────────► Amazon SQS  dd-proto-order-events  (OrderConfirmed/OrderCancelled, F9)
                     └──────────► Amazon SQS  dd-proto-merchant-orders  (OrderCreated, + DLQ, 5 receives)
                                         │ event source mapping, partial batch failures
                                         ▼
                              Lambda dd-proto-merchant-worker              S-08 Merchant Integration
                                 ├──► Amazon DynamoDB  merchant-transmissions (idempotent put)
                                 └──► Amazon SQS dd-proto-order-inbox (+ DLQ)   merchant.events
                                         ▼
                              Lambda dd-proto-order-events (in VPC) ──► RDS: PAYMENT_AUTHORIZED → SENT_TO_MERCHANT → CONFIRMED / CANCELLED
```

| Path | Content |
|---|---|
| `infrastructure/` | Terraform (VPC, subnets, security groups, SQS VPC endpoint, RDS, DynamoDB, SQS + DLQs, 5 Lambda functions, event source mappings, EventBridge schedule, HTTP API, alarms, dashboard) |
| `src/order_service/` | S-06: API handler, merchant-event consumer, outbox relay, admin (migrate/stats/verify), `schema.sql` |
| `src/merchant_worker/` | S-08 worker (SQS → simulated POS → DynamoDB → inbox queue) |
| `client/` | `demo_flow.py` (end-to-end), `load_test.py` (latency), `probe.py` (availability probe) — Python standard library only |
| `chaos/` | Resilience drills for Scenarios A, B and C, and `collect_evidence.sh` |
| `tests/` | `pytest` suite (real PostgreSQL + moto) and `local_stack.py` (runs the slice locally without AWS) |
| `setup.sh` / `teardown.sh` | Provision / destroy everything (Floci mode when `AWS_ENDPOINT_URL` is set) |
| `floci/` | Run the same slice on the Floci AWS emulator: `docker-compose.yml`, `run_floci.sh`, README with the fidelity table |

Every script writes its evidence to `delivery_4/evidence/` (`delivery_4/evidence/floci/` when run through
`floci/run_floci.sh`); rebuilding the report
(`cd tools && npm run build -- delivery_4`) inserts that evidence into `group2_delivery4.pdf`.

## 0. Fastest path — everything in one command from AWS CloudShell

1. Start the Learner Lab, wait for the green dot, click **AWS** to open the console (region **N. Virginia**).
2. Open **CloudShell** (terminal icon in the top bar). It already has AWS CLI v2, Python 3, pip, git and
   the lab credentials; `setup.sh` installs Terraform in `~/bin`. (No CloudShell in your lab? Use the
   Learner Lab terminal with the same commands.)
3. Get the code — public repository: `git clone <repo-url> && cd <repo>/prototype`.
   Private repository: on Windows run `.\tools\finalize_repo.ps1 -PackPrototype`, upload
   `prototype_upload.zip` with **Actions → Upload file**, then `unzip -o prototype_upload.zip && cd prototype`.
4. Run it detached, because CloudShell ends idle sessions:
   ```bash
   chmod +x *.sh chaos/*.sh
   nohup ./run_all.sh > run_all.log 2>&1 &
   tail -f run_all.log          # Ctrl+C stops only the tail; reconnect and tail again if the tab closes
   ```
   CloudShell measures inactivity by keyboard input: keep the tab open and press Enter every ~15 min.
   If the session still ends, open CloudShell again and continue with `./run_all.sh --skip-setup`.
5. While it runs (≈ 45–60 min), take the console screenshots listed in section 3.
6. At the end: **Actions → Download file** → `<repo>/prototype/evidence_bundle.zip` (or
   `prototype/evidence_bundle.zip`), then on Windows:
   `.\tools\finalize_repo.ps1 -Evidence "$HOME\Downloads\evidence_bundle.zip"`.
7. Check in the console that the RDS instance and the Lambda functions are gone (run `./teardown.sh` if not).

`./run_all.sh --keep` leaves the resources running (for screenshots or re-runs); `./run_all.sh --skip-setup`
reuses an existing deployment. A failed step is reported and the run continues, so teardown always happens.

## 1. Prerequisites

| Tool | Version | Notes |
|---|---|---|
| AWS Academy Learner Lab | active session | Region **us-east-1** (or us-west-2). Lab budget ≈ $0.05/h while deployed |
| AWS CLI | v2 | credentials from **AWS Details → AWS CLI** |
| Terraform | ≥ 1.5 | `setup.sh` installs 1.9.8 automatically on Linux (Learner Lab terminal) |
| Python | ≥ 3.10 with `pip` | only the standard library is used by the clients |
| curl, bash | any | Windows: use WSL or Git Bash |

The simplest environment is the **Learner Lab browser terminal** (Linux, AWS CLI already configured).
On your own machine:

1. Start the lab and wait for the green dot. Open **AWS Details → AWS CLI: Show**.
2. Paste the three lines into `~/.aws/credentials` under `[default]` (they expire with the session, ~4 h).
3. `aws sts get-caller-identity` must print the `voclabs` assumed role.

## 2. Deploy (≈ 10–12 minutes, mostly RDS creation)

```bash
git clone <repo-url> && cd <repo>/prototype
chmod +x setup.sh teardown.sh chaos/*.sh
./setup.sh
```

`setup.sh` checks the tools and the `LabRole`, builds the two Lambda packages (`pg8000` is pure
Python, cross-built for Linux/Python 3.12), downloads the RDS CA bundle for verified TLS, runs
`terraform init` + `apply`, stores the outputs in `client/outputs.json`, runs the schema migration
(Terraform invokes the admin function) and finishes with `GET /health?deep=true`.

Optional settings: copy `infrastructure/terraform.tfvars.example` to `terraform.tfvars`.
If your lab allows Multi-AZ RDS, set `db_multi_az = true` so Scenarios B and C perform a real failover.

## 3. Demonstrate the vertical slice

```bash
python3 client/demo_flow.py          # evidence 01: create, replay, conflict, decline, CONFIRMED, CANCELLED
python3 client/load_test.py          # evidence 02: 300 checkouts, p50/p95/p99, async completion time
./chaos/collect_evidence.sh          # evidence 00: deployed resources, queues, RDS, DynamoDB, logs, alarms
```

Manual checks with `curl` (replace `$API`, from `terraform -chdir=infrastructure output -raw api_url`):

```bash
KEY=demo-$(date +%s)
curl -s -X POST "$API/v1/orders" -H "content-type: application/json" -H "Idempotency-Key: $KEY" -d '{
  "consumer_id":"consumer-1","store_id":"store-001","payment_method_token":"tok_visa",
  "delivery_address":{"line1":"Cra 7 # 40-62","city":"Bogota"},
  "items":[{"item_id":"burger","name":"Burger","quantity":2,"unit_price_cents":1250}]}'
curl -s "$API/v1/orders/<order_id>"            # PAYMENT_AUTHORIZED -> SENT_TO_MERCHANT -> CONFIRMED
```

| Behaviour | How to trigger |
|---|---|
| Merchant rejects → order `CANCELLED`, payment `VOID` requested | `"store_id": "store-closed-001"` |
| Payment declined → `402`, no order | `"payment_method_token": "tok_decline"` |
| Replay → same order, header `idempotent-replay: true` | repeat the request with the same `Idempotency-Key` |
| Key reused with another body → `409` | change the body, keep the key |

**Screenshots for the report** — save PNG files in `delivery_4/evidence/screenshots/` (they are added
to the PDF automatically). Recommended: `api_gateway_routes.png`, `lambda_functions.png`,
`sqs_queues.png`, `dynamodb_items.png`, `rds_instance.png`, `cloudwatch_dashboard.png`,
`scenario_c_dashboard.png`. The PDF build includes every image in that folder.

## 4. Resilience drills

| Script | Scenario | What it does | Duration |
|---|---|---|---|
| `chaos/scenario_a.sh` | A — instance failure | A1: S-06 crashes after commit (30 %) and hangs until timeout (10 %) under a probe. A2: worker fails every message → 5 receives → DLQ → fix → redrive. A3: worker concurrency 0 → backlog → restore → drain | ≈ 15 min |
| `chaos/scenario_b.sh` | B — AZ unavailable | Moves every in-VPC function to the surviving AZ, then reboots RDS (forced failover if Multi-AZ) under a probe; rebalances afterwards | ≈ 8 min |
| `chaos/scenario_c.sh [--hold 180]` | C — database unavailable | Reboots RDS (failover if Multi-AZ) under a probe; `--hold N` also blocks port 5432 for N s to cover the 2–5 min window | 6–9 min |

The probe (`client/probe.py`) places one order every 0.5 s with a single attempt so failures are
visible, then retries each failed order with its original `Idempotency-Key` and calls the admin
function to prove that every acknowledged order exists exactly once.

## 5. Tear down — do not skip

```bash
./teardown.sh        # terraform destroy; Lambda VPC interfaces may take 10–20 min to release
```

RDS keeps consuming the lab budget while the lab is stopped. If the session expired, start the lab
again, refresh the credentials and run `./teardown.sh`.

## 6. Run it locally (no AWS)

**Full deployment on the Floci emulator** (Docker; same Terraform, real Lambda and PostgreSQL containers) —
this is how the evidence in `delivery_4/evidence/floci/` was produced. See [`floci/README.md`](floci/README.md):

```bash
docker compose -f floci/docker-compose.yml up -d
./floci/run_floci.sh            # setup + demo + load test + drills A, B, C (≈ 30 min)
```

**Handlers only, in-process** (no Docker for the AWS side):

```bash
pip install pg8000 "moto[sqs,dynamodb]" boto3 pytest
# PostgreSQL 16 listening on 127.0.0.1:5432 (e.g. docker run -e POSTGRES_PASSWORD=postgres -p 5432:5432 postgres:16)
createdb -h 127.0.0.1 -U postgres orders_test
DB_PASSWORD=postgres python -m pytest -q tests                      # 10 tests
DB_PASSWORD=postgres DB_NAME=orders_test python tests/local_stack.py --port 8080 &
API_URL=http://127.0.0.1:8080 EVIDENCE_DIR=/tmp/evidence python client/demo_flow.py
```

## 7. Learner Lab constraints and how the slice handles them

| Constraint | Decision |
|---|---|
| No IAM role creation | All functions use the pre-created `LabRole`; Terraform (not CDK, which needs bootstrap roles) |
| RDS limited to small classes; Multi-AZ may be blocked | `db.t3.micro`, `db_multi_az` variable; Single-AZ behaviour is documented as a lab-only gap |
| Low Lambda concurrency quota | Event-source `maximum_concurrency` 5 (worker) and 2 (inbox); clients default to ≤ 8 parallel requests |
| Session expires after ~4 h, resources persist and bill | `teardown.sh`; no NAT Gateway (SQS reached through a VPC endpoint) |
| Secrets Manager not essential | DB password generated by Terraform and passed as an encrypted Lambda environment variable (production design keeps Secrets Manager, D3 §8.2) |
