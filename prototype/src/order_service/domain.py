"""Order domain rules for the prototype vertical slice (S-06 + stubbed S-04/S-07/S-12).

The synchronous collaborators of checkout in Delivery 2 (C3 ValidateCart on S-04,
C4 QuoteWindow on S-12 and C5 Authorize on S-07) are represented by deterministic
in-process stubs so that the slice stays inside AWS Academy limits while keeping
the same call order and failure semantics.
"""
from __future__ import annotations

import hashlib
import json
import os
import time
import uuid
from datetime import datetime, timedelta, timezone

NAMESPACE = uuid.UUID("6f1c3c2e-5d0a-4d5e-9a57-2b8a2b1d0d02")

DELIVERY_FEE_CENTS = 299
SERVICE_FEE_RATE = 0.10
TAX_RATE = 0.08
MAX_ITEMS = 25
MAX_ORDER_CENTS = 50_000          # payment stub declines above $500
DECLINE_TOKENS = {"tok_decline", "tok_insufficient_funds"}

# Order state machine from Delivery 1 (FR-05) — transitions applied by S-06.
MERCHANT_TRANSITIONS = {
    "OrderTransmitted": ({"PAYMENT_AUTHORIZED"}, "SENT_TO_MERCHANT"),
    "MerchantOrderAccepted": ({"PAYMENT_AUTHORIZED", "SENT_TO_MERCHANT"}, "CONFIRMED"),
    "MerchantOrderRejected": ({"PAYMENT_AUTHORIZED", "SENT_TO_MERCHANT"}, "CANCELLED"),
}


class ValidationError(Exception):
    def __init__(self, message: str, field: str | None = None):
        super().__init__(message)
        self.field = field


def request_hash(body: dict) -> str:
    canonical = json.dumps(body, sort_keys=True, separators=(",", ":"))
    return hashlib.sha256(canonical.encode()).hexdigest()


def validate_idempotency_key(key: str | None) -> str:
    if not key or not 8 <= len(key) <= 64 or not all(c.isalnum() or c in "-_" for c in key):
        raise ValidationError("Header Idempotency-Key is required (8-64 chars: letters, digits, '-', '_')",
                              "Idempotency-Key")
    return key


def validate_cart(body: dict) -> dict:
    """Stub of S-04 ValidateCart (C3): structural and price validation."""
    if not isinstance(body, dict):
        raise ValidationError("Body must be a JSON object")
    for field in ("consumer_id", "store_id", "payment_method_token", "delivery_address"):
        if not body.get(field):
            raise ValidationError(f"'{field}' is required", field)
    items = body.get("items")
    if not isinstance(items, list) or not 1 <= len(items) <= MAX_ITEMS:
        raise ValidationError(f"'items' must contain 1-{MAX_ITEMS} lines", "items")
    clean = []
    for i, item in enumerate(items, start=1):
        try:
            qty = int(item["quantity"])
            price = int(item["unit_price_cents"])
            clean.append({"line_no": i, "item_id": str(item["item_id"]), "name": str(item.get("name", item["item_id"])),
                          "quantity": qty, "unit_price_cents": price})
        except (KeyError, TypeError, ValueError) as exc:
            raise ValidationError(f"items[{i - 1}] needs item_id, quantity, unit_price_cents", "items") from exc
        if not 1 <= qty <= 50 or price < 0:
            raise ValidationError(f"items[{i - 1}] has an invalid quantity or price", "items")
    return {**body, "items": clean}


def price(items: list[dict]) -> dict:
    subtotal = sum(i["quantity"] * i["unit_price_cents"] for i in items)
    fees = DELIVERY_FEE_CENTS + round(subtotal * SERVICE_FEE_RATE)
    tax = round(subtotal * TAX_RATE)
    return {"subtotal_cents": subtotal, "fees_cents": fees, "tax_cents": tax, "total_cents": subtotal + fees + tax}


def quote_window(now: datetime | None = None) -> tuple[datetime, datetime]:
    """Stub of S-12 QuoteWindow (C4): 30-45 minute delivery window."""
    now = now or datetime.now(timezone.utc)
    return now + timedelta(minutes=30), now + timedelta(minutes=45)


def authorize_payment(idem_key: str, amount_cents: int, token: str) -> dict:
    """Stub of S-07 Authorize (C5). Idempotent by key: same key -> same intent id."""
    latency_ms = int(os.environ.get("PAYMENT_LATENCY_MS", "120"))
    if latency_ms:
        time.sleep(latency_ms / 1000)
    intent = "pi_" + hashlib.sha256(f"auth:{idem_key}".encode()).hexdigest()[:24]
    if token in DECLINE_TOKENS or amount_cents > MAX_ORDER_CENTS:
        return {"approved": False, "intent_id": intent, "reason": "card_declined"}
    return {"approved": True, "intent_id": intent}


def new_order_id(idem_key: str) -> str:
    """Deterministic per idempotency key, so a replay can never mint a second id."""
    return str(uuid.uuid5(NAMESPACE, f"order:{idem_key}"))


def event_id(aggregate_id: str, event_type: str, version: int) -> str:
    return str(uuid.uuid5(NAMESPACE, f"{aggregate_id}:{event_type}:{version}"))


def envelope(event_type: str, aggregate_id: str, version: int, payload: dict) -> dict:
    return {
        "event_id": event_id(aggregate_id, event_type, version),
        "event_type": event_type,
        "aggregate_id": aggregate_id,
        "sequence": version,
        "occurred_at": datetime.now(timezone.utc).isoformat(),
        "schema_version": 1,
        "producer": "S-06",
        "payload": payload,
    }
