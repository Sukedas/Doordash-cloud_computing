#!/usr/bin/env python3
"""Availability probe used during the resilience drills.

Sends one checkout every --interval seconds (single attempt, to *observe* failures) for
--duration seconds, then retries every failed request with its original Idempotency-Key
(client recovery, ADR-14) and verifies through the admin function that no order was lost or
duplicated. Writes a JSON summary (for the drill scripts) and an evidence fragment.

Usage: python client/probe.py --label scenario_c --duration 300 [--interval 0.5]
"""
import argparse
import json
import subprocess
import sys
import time
from collections import Counter
from concurrent.futures import ThreadPoolExecutor

from common import (api_url, evidence_dir, md_table, new_key, order_payload, outputs, place_order_with_retry,
                    request, summarize)


def admin(action: dict) -> dict:
    fn = outputs()["functions"]["order-admin"]
    out = evidence_dir() / ".admin_out.json"
    # The payload goes through a file: a verify call carries ~1,000 keys (> 32 KB), above the Windows
    # command-line limit (WinError 206), which silently left verify empty in long drills.
    payload = evidence_dir() / ".admin_in.json"
    payload.write_text(json.dumps(action), encoding="utf-8")
    subprocess.run(["aws", "lambda", "invoke", "--function-name", fn, "--cli-binary-format", "raw-in-base64-out",
                    "--payload", f"fileb://{payload}", str(out)], check=True, capture_output=True)
    return json.loads(out.read_text())


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--label", required=True)
    ap.add_argument("--duration", type=float, default=120)
    ap.add_argument("--interval", type=float, default=0.5)
    args = ap.parse_args()
    base = api_url()

    sent, t0 = [], time.time()
    pool = ThreadPoolExecutor(16)

    def fire(i):
        key, payload = new_key(args.label[:10]), order_payload(i)
        ts = time.time() - t0
        status, headers, body, ms = request("POST", f"{base}/v1/orders", payload, {"Idempotency-Key": key}, timeout=12)
        return {"i": i, "t": ts, "status": status, "ms": ms, "key": key, "payload": payload,
                "order_id": body.get("order_id")}

    futures, i = [], 0
    while time.time() - t0 < args.duration:
        futures.append(pool.submit(fire, i))
        i += 1
        time.sleep(args.interval)
    sent = sorted((f.result() for f in futures), key=lambda r: r["t"])
    failed = [r for r in sent if r["status"] != 201]

    # Outage window as observed by the client.
    first_fail = min((r["t"] for r in failed), default=None)
    last_fail = max((r["t"] for r in failed), default=None)
    codes = Counter(r["status"] for r in sent)

    # Per-10-second timeline.
    buckets = {}
    for r in sent:
        b = int(r["t"] // 10) * 10
        ok, err = buckets.get(b, (0, 0))
        buckets[b] = (ok + (r["status"] == 201), err + (r["status"] != 201))
    timeline = [[f"{b:>4}-{b + 10:<4} s", ok, err, f"{100 * ok / (ok + err):.0f} %"] for b, (ok, err) in sorted(buckets.items())]

    print(f"Recovering {len(failed)} failed checkouts with their original Idempotency-Key...")
    recovered = list(ThreadPoolExecutor(4).map(
        lambda r: (r, place_order_with_retry(base, r["payload"], r["key"])), failed))
    recovery = summarize([res[3] for _, res in recovered])
    still_failed = [r for r, res in recovered if res[0] not in (200, 201)]

    keys = [r["key"] for r in sent if r["status"] == 201] + [r["key"] for r, res in recovered if res[0] in (200, 201)]
    try:
        verify = admin({"action": "verify", "idempotency_keys": keys})
        stats = admin({"action": "stats"})
    except (Exception, SystemExit) as exc:  # noqa: BLE001 - e.g. local run without AWS CLI
        verify, stats = {"error": str(exc)}, {}

    summary = {
        "label": args.label, "requests": len(sent), "status_codes": dict(codes), "failed_first_attempt": len(failed),
        "first_failure_s": first_fail, "last_failure_s": last_fail,
        "observed_outage_s": (last_fail - first_fail + args.interval) if failed else 0,
        "latency_ok": summarize([r["ms"] for r in sent if r["status"] == 201]),
        "recovered": len(failed) - len(still_failed), "not_recovered": len(still_failed),
        "recovery_time_ms": recovery, "verified_orders": verify.get("found"), "acknowledged_keys": len(keys),
        "missing_orders": len(verify.get("missing", [])) if "missing" in verify else None,
        "duplicate_payment_intents": stats.get("duplicate_payment_intents"),
    }
    (evidence_dir() / f".{args.label}_probe.json").write_text(json.dumps(summary, indent=2))

    lat = summary["latency_ok"]
    md = f"""
Probe: one checkout every {args.interval} s for {args.duration:.0f} s ({len(sent)} requests, single attempt each).

- First-attempt status codes: {", ".join(f"`{k}`×{v}" for k, v in sorted(codes.items()))}
- Client-observed failure window: **{summary['observed_outage_s']:.1f} s**
  (first failure t+{first_fail if first_fail is not None else 0:.1f} s, last failure t+{last_fail if last_fail is not None else 0:.1f} s)
- Successful checkout latency: p50 **{lat.get('p50', 0):.0f} ms**, p95 **{lat.get('p95', 0):.0f} ms**, max {lat.get('max', 0):.0f} ms
- Failed checkouts recovered by client retry with the same key: **{summary['recovered']} / {len(failed)}**
  (recovery time p50 {recovery.get('p50', 0) / 1000:.1f} s, max {recovery.get('max', 0) / 1000:.1f} s)
- Data check (admin `verify`): **{summary['verified_orders']} / {len(keys)}** acknowledged orders present in RDS,
  missing **{summary['missing_orders']}**, duplicate payment intents **{summary['duplicate_payment_intents']}**

{md_table(["Window", "201", "errors", "success"], timeline)}
"""
    (evidence_dir() / f"{args.label}_probe.md").write_text(md.strip() + "\n", encoding="utf-8")
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    sys.exit(main())
