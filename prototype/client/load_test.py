#!/usr/bin/env python3
"""Closed-loop load test of POST /v1/orders. Writes delivery_4/evidence/02_load_test.md and a CSV.

Usage: python client/load_test.py [--requests 300] [--concurrency 8]
Keep concurrency <= 10: Learner Lab accounts have a low Lambda concurrency quota.
"""
import argparse
import os
import csv
import random
import time
from collections import Counter
from datetime import datetime
from concurrent.futures import ThreadPoolExecutor

from common import api_url, evidence_dir, md_table, new_key, order_payload, request, summarize, write_evidence


def one(base: str, i: int):
    key = new_key("load")
    status, headers, body, ms = request("POST", f"{base}/v1/orders", order_payload(i), {"Idempotency-Key": key})
    return {"i": i, "status": status, "ms": ms, "order_id": body.get("order_id", ""), "t": time.time()}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--requests", type=int, default=300)
    ap.add_argument("--concurrency", type=int, default=8)
    ap.add_argument("--sample", type=int, default=25, help="orders polled until CONFIRMED")
    args = ap.parse_args()
    base = api_url()

    print(f"Warm-up (10 requests)...")
    for i in range(10):
        one(base, 10_000 + i)

    print(f"Running {args.requests} requests with concurrency {args.concurrency} against {base}")
    started = time.time()
    with ThreadPoolExecutor(args.concurrency) as pool:
        results = list(pool.map(lambda i: one(base, i), range(args.requests)))
    duration = time.time() - started
    ok = [r for r in results if r["status"] == 201]
    codes = Counter(r["status"] for r in results)
    lat = summarize([r["ms"] for r in ok])

    print("Measuring asynchronous completion (201 -> CONFIRMED) on a sample...")
    sample = random.sample(ok, min(args.sample, len(ok)))
    completion = []
    deadline = time.time() + 120
    pending = {r["order_id"]: r["t"] for r in sample}
    while pending and time.time() < deadline:
        for oid, t0 in list(pending.items()):
            s, _, body, _ = request("GET", f"{base}/v1/orders/{oid}")
            if s == 200 and body["status"] in ("CONFIRMED", "CANCELLED"):
                # Server-side timestamps from the state history: CREATED -> terminal state.
                hist = {h["to_status"]: datetime.fromisoformat(h["at"]) for h in body["state_history"]}
                completion.append((hist[body["status"]] - hist["CREATED"]).total_seconds() * 1000)
                pending.pop(oid)
        time.sleep(0.5)
    comp = summarize(completion)

    with open(evidence_dir() / "02_load_test_latencies.csv", "w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=["i", "status", "ms", "order_id", "t"])
        w.writeheader()
        w.writerows(results)

    rows = [["Checkout POST /v1/orders (201 only)", lat.get("n", 0), lat.get("p50", 0), lat.get("p95", 0),
             lat.get("p99", 0), lat.get("max", 0)]]
    if comp:
        rows.append(["Async completion 201 → CONFIRMED (sampled)", comp["n"], comp["p50"], comp["p95"],
                     comp["p99"], comp["max"]])
    emulated = bool(os.environ.get("AWS_ENDPOINT_URL")) or "localhost" in base or "127.0.0.1" in base
    path_note = ("on the Floci emulator over loopback (no Internet or cross-AZ hops: a lower bound, not an AWS "
                 "latency; the SQS poller drains one batch per second)" if emulated
                 else "includes the Internet round trip to API Gateway")
    body = f"""
- Requests: **{args.requests}**, client concurrency **{args.concurrency}**, duration **{duration:.1f} s**,
  throughput **{args.requests / duration:.1f} req/s** (≈ {args.requests / duration * 3600:,.0f} req/h).
- Status codes: {", ".join(f"`{k}`×{v}" for k, v in sorted(codes.items()))}
  (429 = API Gateway / Lambda throttling of the Learner Lab quota, 503 = database unavailable).
- Sampled orders still not terminal after 120 s: **{len(pending)}**.

{md_table(["Measurement", "n", "p50 ms", "p95 ms", "p99 ms", "max ms"], rows)}

Checkout latency is measured at the client ({path_note}); the payment stub
adds a fixed 120 ms that stands in for the external authorization hop (C5). Asynchronous completion uses the
server-side state-history timestamps (CREATED → CONFIRMED), i.e. outbox publish + SQS + S-08 + inbox + S-06.
"""
    write_evidence("02_load_test.md", "Evidence 2 — latency under load (prototype)", body)


if __name__ == "__main__":
    main()
