#!/usr/bin/env python3
"""Demonstrates the complete vertical slice end to end and writes delivery_4/evidence/01_end_to_end.md.

Client -> API Gateway -> S-06 Lambda -> RDS (order + outbox) -> SQS -> S-08 worker -> DynamoDB
       -> SQS inbox -> S-06 consumer -> RDS (CONFIRMED)
"""
import json
import time

from common import api_url, new_key, order_payload, request, write_evidence

TRANSCRIPT: list[str] = []


def compact(body: dict) -> dict:
    """Report view of an order: drop bulky fields, render the state history as a path."""
    if isinstance(body, dict) and "state_history" in body:
        return {"order_id": body["order_id"], "status": body["status"], "total_cents": body.get("total_cents"),
                "cancel_reason": body.get("cancel_reason"), "items": len(body.get("items", [])),
                "state_history": " -> ".join(h["to_status"] for h in body["state_history"])}
    return body


def show(step: str, method: str, path: str, status: int, headers: dict, body: dict, ms: float, req=None):
    keep = {k: headers[k] for k in ("idempotent-replay", "retry-after", "location") if k in headers}
    block = [f"**{step}** — `{method} {path}` → **{status}** in {ms:.0f} ms"]
    if req is not None:
        block.append("Request:\n\n```json\n" + json.dumps(req, separators=(", ", ": ")) + "\n```")
    if keep:
        block.append(f"Response headers: `{json.dumps(keep)}`")
    block.append("```json\n" + json.dumps(compact(body), indent=2) + "\n```")
    TRANSCRIPT.append("\n\n".join(block))
    print(f"[{status}] {step} ({ms:.0f} ms)")


def wait_for(base: str, order_id: str, terminal=("CONFIRMED", "CANCELLED"), timeout=90):
    start, seen = time.time(), []
    while time.time() - start < timeout:
        status, _, body, _ = request("GET", f"{base}/v1/orders/{order_id}")
        if status == 200 and (not seen or seen[-1][1] != body["status"]):
            seen.append((round(time.time() - start, 2), body["status"]))
            print(f"   t+{seen[-1][0]:>5.2f}s status={body['status']}")
        if status == 200 and body["status"] in terminal:
            return body, seen, time.time() - start
        time.sleep(0.5)
    return None, seen, timeout


def main():
    base = api_url()
    print(f"API: {base}")
    s, h, b, ms = request("GET", f"{base}/health?deep=true")
    show("1. Health check (deep, includes RDS)", "GET", "/health?deep=true", s, h, b, ms)

    key, payload = new_key("demo"), order_payload(7)
    s, h, created, ms = request("POST", f"{base}/v1/orders", payload, {"Idempotency-Key": key})
    show("2. Place order", "POST", "/v1/orders", s, h, created, ms, req={"Idempotency-Key": key, **payload})
    assert s == 201, f"expected 201, got {s}: {created}"
    order_id, t_created = created["order_id"], time.time()

    s, h, b, ms = request("POST", f"{base}/v1/orders", payload, {"Idempotency-Key": key})
    show("3. Client retry with the same Idempotency-Key (replay, no second order)", "POST", "/v1/orders", s, h, b, ms)
    assert b.get("order_id") == order_id and h.get("idempotent-replay") == "true"

    changed = dict(payload, items=payload["items"][:1])
    s, h, b, ms = request("POST", f"{base}/v1/orders", changed, {"Idempotency-Key": key})
    show("4. Same key, different body (rejected)", "POST", "/v1/orders", s, h, b, ms)

    s, h, b, ms = request("POST", f"{base}/v1/orders", order_payload(8, token="tok_decline"),
                          {"Idempotency-Key": new_key("demo")})
    show("5. Declined card (no order is created)", "POST", "/v1/orders", s, h, b, ms)

    print("6. Waiting for the asynchronous saga (SQS -> worker -> inbox -> S-06)...")
    final, seen, _ = wait_for(base, order_id)
    waited = time.time() - t_created
    s, h, b, ms = request("GET", f"{base}/v1/orders/{order_id}")
    show(f"6. Order after the worker consumed the message ({waited:.1f} s after creation)", "GET",
         f"/v1/orders/{order_id}", s, h, b, ms)

    rej_key = new_key("demo")
    s, h, rej, ms = request("POST", f"{base}/v1/orders", order_payload(9, store="store-closed-001"),
                            {"Idempotency-Key": rej_key})
    final_rej, seen_rej, waited_rej = wait_for(base, rej["order_id"]) if s == 201 else (None, [], 0)
    s2, h2, b2, ms2 = request("GET", f"{base}/v1/orders/{rej['order_id']}") if s == 201 else (s, h, rej, ms)
    show("7. Merchant rejects (closed store) -> compensation: order CANCELLED, payment VOID requested", "GET",
         f"/v1/orders/{rej.get('order_id')}", s2, h2, b2, ms2)

    timeline = "\n".join(f"| t+{t:.2f} s | {st} |" for t, st in seen)
    body = f"""
Order `{order_id}` was **{final['status'] if final else 'NOT TERMINAL'}** when polled {waited:.1f} s after the API
returned 201 (steps 3-5 ran in between; evidence 2 measures the asynchronous completion time precisely).

| Time after polling started | Status observed by the client |
|---|---|
{timeline}

{(chr(10) * 2).join(TRANSCRIPT)}
"""
    write_evidence("01_end_to_end.md", "Evidence 1 — complete request flow through the vertical slice", body)


if __name__ == "__main__":
    main()
