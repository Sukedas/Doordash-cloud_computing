# Delivery 4 — Prototype, Resilience & Final Architecture

Team 2's final integrated report for the DoorDash-style platform.

| Path | Description |
|---|---|
| `group2_delivery4.pdf` | Final Integrated Project Report (generated) |
| `src/group2_delivery4.md` | Report source; `<!-- INCLUDE -->` blocks pull the evidence files below |
| `diagrams/prototype_slice.dot` | Vertical slice (same Terraform for AWS Academy and the Floci emulator) |
| `diagrams/regional_cell_v2.dot` | Revised regional cell (Delivery 4 changes highlighted) |
| `cost/final_model.py` | Reproduces the Delivery 3 capacity/cost model and applies the Delivery 4 changes |
| `cost/capacity_model_final.csv` | Tasks per service, D3 vs D4, and utilisation after losing one AZ |
| `cost/scenario_analysis.csv` | Final quantitative table (normal, peak, 20×, scenarios A and B) |
| `cost/cost_model_final.csv` · `cost/resilience_cost_delta.csv` | Final monthly cost and cost of resilience |
| `evidence/floci/` | **Evidence used in the report**: the campaign run on the Floci AWS emulator (`prototype/floci/run_floci.sh`) |
| `evidence/floci/run1_linux/` | Archive of the first Floci run (Linux sandbox): source of finding F9, including the load test before and after the routing change |
| `evidence/` | Written by `prototype/client/*.py` and `prototype/chaos/*.sh` when run against AWS Academy |
| `evidence/screenshots/` | PNG screenshots added to the PDF automatically |
| `evidence/local/` | Test results and a local emulation run (no AWS) |

## Producing the evidence and the PDF

On the Floci emulator (no AWS account): `docker compose -f prototype/floci/docker-compose.yml up -d`, then
`cd prototype && ./floci/run_floci.sh` (writes `evidence/floci/`). In AWS Academy:

```sh
cd ../prototype && ./setup.sh
python3 client/demo_flow.py          # evidence/01_end_to_end.md
python3 client/load_test.py          # evidence/02_load_test.md
./chaos/collect_evidence.sh          # evidence/00_deployment.md (+ screenshots.md)
./chaos/scenario_a.sh                # evidence/03_scenario_a.md
./chaos/scenario_b.sh                # evidence/04_scenario_b.md
./chaos/scenario_c.sh --hold 180     # evidence/05_scenario_c.md
./teardown.sh
python3 ../delivery_4/cost/final_model.py   # only if you change the capacity assumptions
cd ../tools && npm install && npm run build -- delivery_4
```

Copy `Delivery_4.pdf` (the assignment statement) from the course folder `cloud_computing/project/` as in the other deliveries.
