# DoorDash — Cloud-Native Food Delivery Platform

Course project for **Cloud Computing, Semester 2026-III** — Universidad Distrital Francisco José de Caldas
(Eng. Carlos Andrés Sierra, M.Sc.).

**Team 2** designs a scalable, resilient, cloud-native architecture for a DoorDash-style food delivery
platform, focused on **Order Management, Route Optimization & Notifications**.

| Member |
|---|
| Daniel Felipe Barrera Suárez |
| Jaider Camilo Carvajal Marín |
| Nelson David Posso Suárez |
| Edward Julián García Gaitán |
| Julián David Cabrera Barragán |

## Assigned workload

- 50,000+ concurrent orders during peak hours, 1,000+ restaurants, complex routing
- Order state machines, route optimization, merchant integration, real-time delivery tracking
- 99.9 % availability, eventual consistency for order status, time-based SLAs (delivery windows)
- Challenges: multi-region orchestration, merchant API rate limits, delivery driver state

## Project status

| Delivery | Topic | Status | Document |
|---|---|---|---|
| 1 | Requirements & Workload Model | Done | [group2_delivery1.pdf](delivery_1/group2_delivery1.pdf) |
| 2 | Software Architecture | Done | [group2_delivery2.pdf](delivery_2/group2_delivery2.pdf) |
| 3 | Cloud Architecture & Scalability | Done | [group2_delivery3.pdf](delivery_3/group2_delivery3.pdf) |
| 4 | Prototype, Resilience & Final Architecture | Done (evidence from the Floci emulator run) | [group2_delivery4.pdf](delivery_4/group2_delivery4.pdf) |
| Final | Final Integrated Project — report, paper, poster, presentation | Done (rebuild after any new run) | [group2_final_delivery.pdf](final_delivery/group2_final_delivery.pdf) · [paper](final_delivery/group2_paper.pdf) · [poster](final_delivery/group2_poster.pdf) · [slides](final_delivery/group2_presentation.pdf) |

Key results so far:

- **Delivery 1** — 10 use cases, 12 functional requirements (FR-01 – FR-12), 19 non-functional
  requirements (NFR-01 – NFR-19) and a workload model: 75,000 orders/hour and 51.6 M requests/hour at
  peak (36 M of them Dasher location reports), 185,000 concurrent users, ≈ 8.5 TB at launch growing
  ≈ 54 TB/year. Every value is derived from public DoorDash data (SEC filings, engineering blog).
- **Delivery 2** — C4 context diagram, 15 services with APIs, data ownership and scaling
  characteristics, polyglot data architecture, sync/async communication matrix, 10 ADRs and full
  FR → service traceability. Cloud-independent by design.
- **Delivery 3** — AWS cloud architecture across four Regions, ECS Fargate sizing for all 15
  services (118 average / 164 peak tasks), Multi-AZ VPC and data design, MSK/SQS/SNS/EventBridge
  messaging, 20× growth analysis (434 M req/h) and on-demand cost estimates ($64,801 →
  $1,105,834 / month).
- **Delivery 4** — AWS Academy vertical slice of order placement (API Gateway → Lambda S-06 →
  RDS PostgreSQL + transactional outbox → SQS → S-08 worker → DynamoDB → S-06 state machine) built
  with Terraform and `setup.sh`, 10 automated tests and drill scripts for the three failure scenarios,
  all run end to end on the Floci AWS emulator (2,762 orders, 377 failed attempts recovered, 0 lost, 0 duplicated);
  resilience analysis (instance, AZ, database), 8 new ADRs (ADR-11 – ADR-18), AZ-balanced static
  stability (164 / 210 tasks; 960 / 2,342 at 20×), RDS Proxy on all clusters, and a final cost of
  $67,437 → $1,121,644 / month (+4.1 % / +1.4 % for resilience). Expected ordering-path downtime
  ≈ 4.4 of the 43.8 min/month allowed by the 99.9 % SLA.
- **Final Delivery** — one self-contained report that integrates Deliveries 1 – 4 into the final architecture
  (15 services, ADR-01 – ADR-18, four-Region AWS deployment, prototype, resilience, quantitative analysis, cost)
  with end-to-end traceability of all 31 requirements; a 4-page IEEE paper on the course template; an A0 poster;
  an 18-slide presentation with speaker notes. **Answer to the project question:** the revised design holds —
  checkout p95 ≤ 1.54 s in every load and failure case, RPO 0, ≈ 10 % of the monthly error budget, +4.1 % cost.

## Repository structure

```
.
├── README.md
├── TeamsDistribution.pdf          # course team assignment
├── delivery_1/
│   ├── Delivery_1.pdf             # assignment statement
│   ├── group2_delivery1.pdf       # our Requirements & Workload Specification
│   ├── src/group2_delivery1.md    # report source (Markdown)
│   └── diagrams/                  # Graphviz sources (.dot) + rendered .svg
├── delivery_2/
│   ├── Delivery_2.pdf             # assignment statement
│   ├── group2_delivery2.pdf       # our Software Architecture Document
│   ├── src/group2_delivery2.md    # report source (Markdown)
│   └── diagrams/                  # .dot sources, hand-authored service_architecture.svg
├── delivery_3/
│   ├── Delivery_3.pdf             # assignment statement
│   ├── group2_delivery3.pdf       # our Cloud Architecture & Capacity Plan
│   ├── src/group2_delivery3.md    # report source
│   ├── diagrams/                  # official AWS icons + .dot/.svg diagram sources
│   └── cost/                      # capacity model, cost model and pricing sources
├── delivery_4/
│   ├── Delivery_4.pdf             # assignment statement
│   ├── group2_delivery4.pdf       # Delivery 4 report (prototype, resilience, revisions)
│   ├── src/group2_delivery4.md    # report source (includes the generated evidence)
│   ├── diagrams/                  # prototype slice and revised regional cell (.dot/.svg)
│   ├── cost/                      # final_model.py + capacity, scenario and cost CSVs
│   └── evidence/                  # floci/ (emulator run used in the reports) ; local/ (tests) ; AWS runs at the top level
├── final_delivery/                # Final Integrated Project — see final_delivery/README.md
│   ├── group2_final_delivery.pdf  # comprehensive final report (D1–D4 integrated)
│   ├── group2_paper.pdf · group2_poster.pdf · group2_presentation.pdf
│   └── src/ · diagrams/ · traceability/ · defense/
├── prototype/                     # vertical slice for AWS Academy or Floci (floci/) — see prototype/README.md
│   ├── infrastructure/            # Terraform
│   ├── src/                       # S-06 order service, S-08 merchant worker
│   ├── client/                    # demo, load test, availability probe
│   ├── chaos/                     # Scenario A/B/C drills, evidence collection
│   ├── tests/                     # pytest + local emulation
│   └── setup.sh · teardown.sh
├── .github/workflows/             # prototype CI (tests + terraform validate)
└── tools/                         # build.mjs (reports), build_latex.sh (paper/poster/slides), finalize_repo.ps1
```

## Building the documents

Requirements: Node.js 18+ and Microsoft Edge or Google Chrome (used headless to print PDFs).

```sh
cd tools
npm install
npm run build                 # all deliveries
npm run build -- delivery_4   # just one (final = Final Delivery report)
bash build_latex.sh           # paper, poster and presentation (TeX Live / MiKTeX with IEEEtran, tikzposter, qrcode)
```

The build renders every `diagrams/*.dot` file to SVG, converts the Markdown report to HTML with
`tools/report.css`, and prints it to `groupN_deliveryN.pdf`. Set `CHROME_PATH` if the browser is not
in a standard location.

## Prototype (Delivery 4) — quick start

```sh
cd prototype                  # prototype/ after the final rename
./run_all.sh                  # setup → demo → load test → drills A/B/C → evidence zip → teardown (≈ 45–60 min)
```

Without an AWS account, on the Floci emulator (Docker, AWS CLI v2, Terraform, Python 3):

```sh
docker compose -f prototype/floci/docker-compose.yml up -d
cd prototype && ./floci/run_floci.sh     # same campaign; evidence in delivery_4/evidence/floci/
```

For `run_all.sh`: an active AWS Academy Learner Lab session and a Linux shell with AWS CLI v2 and Python 3
(AWS CloudShell or the Learner Lab terminal; `setup.sh` installs Terraform there). Step-by-step
instructions, single-step scripts and troubleshooting: [prototype/README.md](prototype/README.md).

## Final steps (Windows PowerShell)

If this content lives in `group2_final_delivery/` inside the cloned repository, first make it the repository root:
`.\group2_final_delivery\tools\promote_to_repo_root.ps1 -Apply` (dry run without `-Apply`). Then, from the root:

`tools/finalize_repo.ps1` performs the repository chores required by the assignment. If PowerShell blocks
scripts, run it as `powershell -ExecutionPolicy Bypass -File .\tools\finalize_repo.ps1 -Layout` (same for the other switches).

```powershell
.\tools\finalize_repo.ps1 -Layout                      # only if not promoted: CI, chmod +x, lower-case folders, commit
git push                                                # so CloudShell can clone it (or use -PackPrototype)
# ... run prototype/run_all.sh in the Learner Lab, download evidence_bundle.zip ...
.\tools\finalize_repo.ps1 -Evidence "$HOME\Downloads\evidence_bundle.zip"
# ... add console screenshots (PNG) to delivery_4\evidence\screenshots ...
.\tools\finalize_repo.ps1 -Release -Push               # rebuild D3, D4 and final PDFs, commit, tag v1.0-final, push
```

`tools/build.mjs` resolves folder names case-insensitively, so the build works before and after the rename.
