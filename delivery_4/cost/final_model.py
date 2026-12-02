#!/usr/bin/env python3
"""Delivery 4 — final capacity, scenario and cost model (Team 2, DoorDash).

Reproduces the Delivery 3 capacity/cost model exactly and then applies the
resilience changes adopted in Delivery 4:

  * AZ-balanced static stability for the core ordering path: every core service
    runs k tasks in each of the 3 AZs of a Region, with
    k = max(1, ceil(regional_load / (2 x capacity_per_task x 0.9))), so that losing
    one AZ leaves 2k tasks at <= 90 % utilisation without waiting for auto scaling
    (normal utilisation <= 60 %; regional floor 3 tasks = one per AZ, was 2).
  * RDS Proxy in front of every RDS writer (D3 designed it for Order/Payment
    but did not cost it).
  * A third OpenSearch data node per Region (3-AZ zone awareness).
  * CloudWatch Synthetics checkout canary (1 run/min/Region) + 40 extra alarms.

Usage (stdlib only):  python delivery_4/cost/final_model.py
Outputs are written next to this script.
"""
import csv
import math
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
D3 = next(p for p in ROOT.iterdir() if p.is_dir() and p.name.lower() == "delivery_3")

HOURS = 730
SHARES = {"us-east-1": 0.45, "us-west-2": 0.30, "ca-central-1": 0.10, "sa-east-1": 0.15}
FARGATE_VCPU, FARGATE_GB = 0.04048, 0.004445          # $/h (D3 pricing_sources.md)
PEAK_FRACTION = 0.125                                  # 3-hour dinner peak (D3)
NON_CORE_FLOOR1 = {"S-14", "S-15"}                     # D3: 1 task/Region
NON_CORE = {"S-02", "S-14", "S-15"}                    # not on the synchronous ordering path
CHECKOUT_PATH = ["S-01", "S-04", "S-06", "S-07", "S-12"]
AZ_LOSS_MAX_RHO = 0.90                                 # max utilisation tolerated after losing one AZ

# Unit prices added in D4 (us-east-1, on-demand, accessed 2026-11-30)
RDS_PROXY_VCPU_H = 0.015          # RDS Proxy, provisioned instances, per vCPU-hour (min 2 vCPU)
OPENSEARCH_M6G_LARGE_H = 0.128    # m6g.large.search
SYNTH_CANARY_RUN = 0.0012         # CloudWatch Synthetics, per canary run
CW_ALARM_MONTH = 0.10             # standard-resolution alarm
RDS_LARGE_MAZ_H, RDS_2XL_MAZ_H = 0.352, 1.408   # Multi-AZ (D3)

# Latency model for checkout p95 (see report section 7)
T_EXT_MS = 1000  # C5 Authorize p95 budget from Delivery 2 (external processor included), load-independent
T_INT_MS = 200   # C2 10 + C3 50 + C4 100 + S-06 transaction 40 ms at the reference utilisation (D2 budgets)


def load_rows():
    with open(D3 / "cost" / "capacity_model.csv", newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def regional_tasks(row, load, revised):
    sid, cap = row["id"], float(row["capacity_per_task"])
    if revised and sid not in NON_CORE:
        # AZ-balanced static stability: k tasks in each of 3 AZs, sized so that the 2k tasks
        # left after losing one AZ run at <= 90 % utilisation (normal utilisation <= 60 %).
        return {r: 3 * max(1, math.ceil(load * s / (2 * cap * AZ_LOSS_MAX_RHO))) for r, s in SHARES.items()}
    else:
        floor, target = (1 if sid in NON_CORE_FLOOR1 else 2), 0.70
    return {r: max(floor, math.ceil(load * s / (cap * target))) for r, s in SHARES.items()}


def worst_rho(row, load, tasks, lost):
    """Highest regional utilisation after removing `lost(n)` tasks per Region."""
    cap = float(row["capacity_per_task"])
    worst = 0.0
    for r, s in SHARES.items():
        n = tasks[r] - lost(tasks[r])
        worst = max(worst, math.inf if n <= 0 else load * s / (n * cap))
    return worst


def task_cost(row):
    return (float(row["vcpu"]) * FARGATE_VCPU + float(row["gb"]) * FARGATE_GB) * HOURS


def main():
    rows = load_rows()
    cap_out, totals = [], {}
    no_loss = lambda n: 0
    one_task = lambda n: 1
    one_az = lambda n: math.ceil(n / 3)
    scen_rho = {}
    for row in rows:
        out = {"id": row["id"], "name": row["name"], "core_path": row["id"] not in NON_CORE}
        for label, mult in (("avg", 1), ("peak", 1), ("20x_avg", 20), ("20x_peak", 20)):
            base = float(row["peak_load"] if "peak" in label else row["avg_load"]) * mult
            for ver, revised in (("d3", False), ("d4", True)):
                t = regional_tasks(row, base, revised)
                out[f"{ver}_{label}_tasks"] = sum(t.values())
                totals[(ver, label)] = totals.get((ver, label), 0) + sum(t.values())
                if True:
                    for sname, fn in (("normal", no_loss), ("A", one_task), ("B", one_az)):
                        scen_rho[(ver, label, sname, row["id"])] = worst_rho(row, base, t, fn)
        for ver in ("d3", "d4"):
            out[f"{ver}_peak_rho_after_az_loss"] = round(scen_rho[(ver, "peak", "B", row["id"])], 3)
        cap_out.append(out)

    with open(HERE / "capacity_model_final.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(cap_out[0].keys()))
        w.writeheader()
        w.writerows(cap_out)

    # ---- Fargate cost (D3 billing formula) -------------------------------------------
    def fargate(ver, growth):
        a, p = ("20x_avg", "20x_peak") if growth else ("avg", "peak")
        return sum(
            (c[f"{ver}_{a}_tasks"] + PEAK_FRACTION * (c[f"{ver}_{p}_tasks"] - c[f"{ver}_{a}_tasks"])) * task_cost(r)
            for c, r in zip(cap_out, rows)
        )

    d3_cost = {}
    # D3's cost_model.csv has unquoted commas inside some category names, so split from the right.
    with open(D3 / "cost" / "cost_model.csv", encoding="utf-8") as f:
        for line in f.read().splitlines()[1:]:
            if line.strip():
                cat, ini, gro = line.rsplit(",", 2)
                d3_cost[cat] = (float(ini), float(gro))

    rds_writers = (24, 96)                     # D3: 24 Multi-AZ clusters -> 96 shards
    rds_vcpu = (2, 8)                          # db.m6g.large / db.m6g.2xlarge
    delta = {
        "Static stability + 3-task floor (ECS Fargate)": (
            fargate("d4", False) - fargate("d3", False), fargate("d4", True) - fargate("d3", True)),
        "RDS Proxy on every RDS writer": tuple(
            n * v * RDS_PROXY_VCPU_H * HOURS for n, v in zip(rds_writers, rds_vcpu)),
        "Third OpenSearch data node per Region (3-AZ)": (
            4 * OPENSEARCH_M6G_LARGE_H * HOURS, 4 * OPENSEARCH_M6G_LARGE_H * HOURS),
        "Synthetics checkout canary + 40 alarms": (
            (4 * 60 * 24 * 365 / 12) * SYNTH_CANARY_RUN + 40 * CW_ALARM_MONTH,
            (4 * 60 * 24 * 365 / 12) * SYNTH_CANARY_RUN + 40 * CW_ALARM_MONTH),
    }
    multi_az_premium = (
        rds_writers[0] * (RDS_LARGE_MAZ_H / 2) * HOURS,
        rds_writers[1] * (RDS_2XL_MAZ_H / 2) * HOURS,
    )

    DB_CAT = "Databases (RDS/DynamoDB/Timestream/OpenSearch/Redshift)"
    category_map = {
        "Static stability + 3-task floor (ECS Fargate)": "Compute (ECS Fargate)",
        "RDS Proxy on every RDS writer": DB_CAT,
        "Third OpenSearch data node per Region (3-AZ)": DB_CAT,
        "Synthetics checkout canary + 40 alarms": "Monitoring (CloudWatch/X-Ray)",
    }
    final = {k: list(v) for k, v in d3_cost.items() if k != "Total"}
    for item, (i, g) in delta.items():
        final[category_map[item]][0] += i
        final[category_map[item]][1] += g
    tot_i = sum(v[0] for v in final.values())
    tot_g = sum(v[1] for v in final.values())

    with open(HERE / "cost_model_final.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["category", "d3_initial_usd", "d4_initial_usd", "d3_growth_usd", "d4_growth_usd"])
        for k, v in final.items():
            w.writerow([k, round(d3_cost[k][0]), round(v[0]), round(d3_cost[k][1]), round(v[1])])
        w.writerow(["Total", round(d3_cost["Total"][0]), round(tot_i), round(d3_cost["Total"][1]), round(tot_g)])

    with open(HERE / "resilience_cost_delta.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["item", "initial_monthly_usd", "growth_monthly_usd", "status"])
        for item, (i, g) in delta.items():
            w.writerow([item, round(i, 2), round(g, 2), "added in D4"])
        w.writerow(["RDS Multi-AZ premium vs Single-AZ (already in D3)",
                    round(multi_az_premium[0], 2), round(multi_az_premium[1], 2), "kept"])

    # ---- Scenario table ------------------------------------------------------------------
    def path_rho(ver, label, sname):
        return max(scen_rho[(ver, label, sname, s)] for s in CHECKOUT_PATH)

    rho0 = path_rho("d4", "avg", "normal")

    def p95(rho):
        if rho >= 1:
            return "saturated"
        return round(T_EXT_MS + T_INT_MS * (1 - rho0) / (1 - rho))

    scen = [
        ("Normal load", "21.7 M", "avg", "normal"),
        ("Peak load", "51.6 M", "peak", "normal"),
        ("20x growth (average)", "434 M", "20x_avg", "normal"),
        ("20x growth (peak)", "1.032 B", "20x_peak", "normal"),
        ("Instance failure (A) at peak", "51.6 M", "peak", "A"),
        ("AZ failure (B) at peak", "51.6 M", "peak", "B"),
    ]
    with open(HERE / "scenario_analysis.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["scenario", "req_per_hour", "d3_tasks", "d4_tasks", "d3_tasks_available",
                    "d4_tasks_available", "d3_checkout_path_rho", "d4_checkout_path_rho",
                    "d3_p95_ms", "d4_p95_ms"])
        for name, rph, label, sname in scen:
            d3t, d4t = totals[("d3", label)], totals[("d4", label)]
            if sname == "A":
                av3, av4 = d3t - 1, d4t - 1
            else:
                av3, av4 = d3t, d4t
            if sname == "B":
                av3 = sum(n - math.ceil(n / 3)
                          for row in rows for n in regional_tasks(row, float(row["peak_load"]), False).values())
                av4 = sum(n - math.ceil(n / 3)
                          for row in rows for n in regional_tasks(row, float(row["peak_load"]), True).values())
            r3, r4 = path_rho("d3", label, sname), path_rho("d4", label, sname)
            w.writerow([name, rph, d3t, d4t, av3, av4, round(r3, 3), round(r4, 3), p95(r3), p95(r4)])

    # ---- Console summary --------------------------------------------------------------------
    print("Fargate tasks  D3/D4:", {k: totals[k] for k in sorted(totals)})
    print(f"Reference utilisation rho0 = {rho0:.3f}")
    for item, (i, g) in delta.items():
        print(f"  {item}: +${i:,.0f} / +${g:,.0f}")
    print(f"  Multi-AZ premium kept: ${multi_az_premium[0]:,.0f} / ${multi_az_premium[1]:,.0f}")
    print(f"Final total: ${tot_i:,.0f} initial, ${tot_g:,.0f} at 20x "
          f"(D3 ${d3_cost['Total'][0]:,.0f} / ${d3_cost['Total'][1]:,.0f})")
    print(open(HERE / "scenario_analysis.csv", encoding="utf-8").read())


if __name__ == "__main__":
    main()
