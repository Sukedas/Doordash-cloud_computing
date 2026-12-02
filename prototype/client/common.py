"""Shared helpers for the test clients (Python standard library only)."""
from __future__ import annotations

import json
import os
import random
import statistics
import time
import urllib.error
import urllib.request
import uuid
from datetime import datetime, timezone
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]


def outputs() -> dict:
    path = HERE / "outputs.json"
    if not path.exists():
        raise SystemExit("client/outputs.json not found: run ./setup.sh first (or set API_URL)")
    return {k: v["value"] for k, v in json.loads(path.read_text()).items()}


def api_url() -> str:
    return os.environ.get("API_URL") or outputs()["api_url"]


def evidence_dir() -> Path:
    if os.environ.get("EVIDENCE_DIR"):
        out = Path(os.environ["EVIDENCE_DIR"])
        out.mkdir(parents=True, exist_ok=True)
        return out
    d4 = next((p for p in REPO.iterdir() if p.is_dir() and p.name.lower() == "delivery_4"), REPO / "delivery_4")
    out = d4 / "evidence"
    out.mkdir(parents=True, exist_ok=True)
    return out


def now_iso() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S UTC")


def request(method: str, url: str, body: dict | None = None, headers: dict | None = None, timeout: float = 15):
    """Returns (status, headers, json_body, latency_ms). Status 0 = network error."""
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method,
                                 headers={"content-type": "application/json", **(headers or {})})
    start = time.perf_counter()
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            raw, status, hdrs = resp.read(), resp.status, dict(resp.headers)
    except urllib.error.HTTPError as exc:
        raw, status, hdrs = exc.read(), exc.code, dict(exc.headers or {})
    except (urllib.error.URLError, TimeoutError, OSError) as exc:
        return 0, {}, {"error": {"code": "NETWORK", "message": str(exc)}}, (time.perf_counter() - start) * 1000
    latency = (time.perf_counter() - start) * 1000
    try:
        payload = json.loads(raw.decode() or "{}")
    except json.JSONDecodeError:
        payload = {"raw": raw.decode(errors="replace")[:300]}
    return status, {k.lower(): v for k, v in hdrs.items()}, payload, latency


def new_key(prefix: str = "cli") -> str:
    return f"{prefix}-{uuid.uuid4().hex[:24]}"


def order_payload(i: int = 0, store: str = "store-001", token: str = "tok_visa") -> dict:
    menu = [("burger", "Classic Burger", 1250), ("fries", "Fries", 450), ("soda", "Soda", 300),
            ("salad", "Garden Salad", 900), ("taco", "Taco", 375)]
    rng = random.Random(i)
    items = [{"item_id": mid, "name": name, "quantity": rng.randint(1, 3), "unit_price_cents": price}
             for mid, name, price in rng.sample(menu, rng.randint(1, 3))]
    return {"consumer_id": f"consumer-{i % 500:04d}", "store_id": store, "payment_method_token": token,
            "delivery_address": {"line1": "Cra 7 # 40-62", "city": "Bogota", "country": "CO"}, "items": items}


def place_order_with_retry(base: str, payload: dict, key: str, budget_s: float = 240):
    """Client retry policy of ADR-14: exponential backoff + jitter, honours Retry-After,
    always the same Idempotency-Key. Returns (status, body, attempts, elapsed_ms, statuses)."""
    start, attempt, statuses = time.perf_counter(), 0, []
    delay = 0.5
    while True:
        attempt += 1
        status, headers, body, _ = request("POST", f"{base}/v1/orders", payload, {"Idempotency-Key": key})
        statuses.append(status)
        elapsed = time.perf_counter() - start
        if status in (200, 201, 400, 402, 409) or elapsed > budget_s:
            return status, body, attempt, elapsed * 1000, statuses
        wait = float(headers.get("retry-after", delay)) if status in (429, 503) else delay
        time.sleep(min(wait, 8) * random.uniform(0.8, 1.2))
        delay = min(delay * 2, 8)


def percentile(values: list[float], p: float) -> float:
    if not values:
        return float("nan")
    ordered = sorted(values)
    k = (len(ordered) - 1) * p / 100
    lo, hi = int(k), min(int(k) + 1, len(ordered) - 1)
    return ordered[lo] + (ordered[hi] - ordered[lo]) * (k - lo)


def summarize(values: list[float]) -> dict:
    if not values:
        return {}
    return {"n": len(values), "min": min(values), "p50": percentile(values, 50), "p95": percentile(values, 95),
            "p99": percentile(values, 99), "max": max(values), "mean": statistics.fmean(values)}


def md_table(headers: list[str], rows: list[list]) -> str:
    def fmt(v):
        return f"{v:,.1f}" if isinstance(v, float) else str(v)
    lines = ["| " + " | ".join(headers) + " |", "|" + "|".join("---" for _ in headers) + "|"]
    lines += ["| " + " | ".join(fmt(c) for c in r) + " |" for r in rows]
    return "\n".join(lines)


def write_evidence(name: str, title: str, body: str) -> Path:
    path = evidence_dir() / name
    path.write_text(f"#### {title}\n\n_Captured {now_iso()} against `{api_url()}`._\n\n{body.strip()}\n",
                    encoding="utf-8")
    print(f"\nEvidence written to {path}")
    return path
