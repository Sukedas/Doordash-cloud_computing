# Running the slice on Floci (local AWS emulator)

[Floci](https://floci.io/aws/) is an open-source (MIT) emulator of the AWS APIs that listens on
`http://localhost:4566`. It runs **Lambda functions and the RDS PostgreSQL instance as real Docker
containers** and emulates API Gateway v2, SQS (including event-source mappings and DLQ redrive),
DynamoDB, EventBridge schedules, CloudWatch Logs/metrics/alarms, SNS, IAM and EC2/VPC resources.

We use it to run the Delivery 4 vertical slice and its three resilience drills **without an AWS
account**, with the **same Terraform, the same Lambda code and the same scripts** as the AWS Academy
path. The only differences are an endpoint override (`aws_endpoint` variable) and the API URL format.
Evidence from this path is written to `delivery_4/evidence/floci/` and is always labelled *Floci*;
it is never presented as an AWS measurement.

## Quick start (Windows with Docker Desktop + Git Bash, macOS or Linux)

```bash
# 0. Requirements: Docker, AWS CLI v2, Terraform >= 1.5 (or OpenTofu), Python 3.10+ with pip
# 1. Start the emulator (Lambda and RDS run as sibling containers, hence the Docker socket mount)
docker compose -f prototype/floci/docker-compose.yml up -d
# 2. Deploy + demo + load test + resource snapshot + drills A, B, C (~ 30 min)
cd prototype
./floci/run_floci.sh
# 3. Rebuild the report with the new evidence
cd ../tools && npm install && npm run build -- delivery_4 && cd ..
# 4. Clean up
AWS_ENDPOINT_URL=http://localhost:4566 ./prototype/teardown.sh   # or simply: docker rm -f floci
```

`run_floci.sh` exports `AWS_ENDPOINT_URL=http://localhost:4566` and dummy credentials (`test`/`test`);
`setup.sh` and `teardown.sh` switch to *Floci mode* whenever that variable is set:

| Step | AWS Academy | Floci mode |
|---|---|---|
| Credentials | Learner Lab session | `test` / `test` (any non-empty value) |
| `LabRole` | pre-created by the lab | created by `setup.sh` (`aws iam create-role`) |
| Terraform provider | default endpoints | `-var aws_endpoint=http://localhost:4566` (all services) |
| PostgreSQL TLS | `require`, RDS CA bundle pinned | `-var db_ssl=disable` with the stock `postgres:16-alpine` image (TLS off); `FLOCI_DB_SSL=require` with a TLS-enabled image |
| API base URL | `https://<api-id>.execute-api.<region>.amazonaws.com` | `http://localhost:4566/restapis/<api-id>/$default/_user_request_` |
| Evidence folder | `delivery_4/evidence/` | `delivery_4/evidence/floci/` |

## What the emulator reproduces — and what it does not

| Aspect | Fidelity on Floci | Consequence for the evidence |
|---|---|---|
| Request flow, status codes, idempotency, outbox, saga, compensation | Same code paths as AWS (real Lambda containers, real PostgreSQL 16) | Functional results are directly comparable |
| Lambda timeout, crash, environment updates, reserved concurrency = 0 | Enforced by the emulator | Scenario A runs unchanged |
| SQS visibility timeout, `maxReceiveCount`, DLQ, `start-message-move-task`, partial batch failures | Emulated | Scenario A2 (poison message → DLQ → redrive) runs unchanged |
| SQS → Lambda poller throughput | **One poller, one batch per second** per mapping (AWS starts 5 pollers and scales up to the mapping's maximum concurrency) | Asynchronous completion under a burst is **much slower than on AWS**; it measures backlog absorption, not AWS latency |
| Network latency | Loopback (no Internet, no cross-AZ hops) | Checkout latency is a **lower bound**; it is not compared with the 1.5 s p95 target |
| Availability Zones, subnets, security-group filtering | API objects only — no physical isolation | Scenario B's compute evacuation is control-plane only; Scenario C's partition is reproduced with `docker pause` of the RDS container instead of revoking the ingress rule |
| RDS Multi-AZ, failover, RDS Proxy | Not modelled (single container) | The ≈ 40 s / 60–120 s failover figures stay **model estimates** from AWS documentation |
| Scale (thousands of tasks, 4 Regions, cost) | Out of scope | Sizing and cost remain capacity-model results (`delivery_4/cost/final_model.py`) |

## Machines without registry access

Floci pulls `public.ecr.aws/lambda/python:3.12` (Lambda runtime) and `postgres:16-alpine` (RDS) on first
use. The evidence in `delivery_4/evidence/floci/` was produced in a sandbox that could not reach those
registries, so equivalent images were built locally with `offline-images/build.sh` (Ubuntu 24.04 base,
AWS `awslambdaric` + Runtime Interface Emulator; PostgreSQL 16 **with TLS on**, so that run used
`DB_SSL=require` like RDS) and the Floci native binary (`floci-aws-linux-amd64` 2.6.0 from the project's
GitHub releases) was run instead of the container. OpenTofu replaced Terraform for the same reason
(HashiCorp registry unreachable); the configuration is identical. On a normal workstation none of this
is needed.
