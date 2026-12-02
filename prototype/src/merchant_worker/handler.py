"""S-08 Merchant Integration — SQS worker of the Delivery 4 vertical slice.

Consumes order events from the per-merchant work queue (Q1 in Delivery 3), transmits
``OrderCreated`` orders to the merchant (simulated POS call), records the transmission
in its own DynamoDB table and reports the outcome to S-06 through the inbox queue
(``merchant.events``). Other order events are acknowledged and ignored.

Idempotency: the transmission record is written with ``attribute_not_exists(order_id)``.
On a redelivery the stored outcome is re-emitted with the same deterministic event ids,
so S-06 deduplicates it; a crash between the write and the send therefore loses nothing.
"""
from __future__ import annotations

import json
import os
import random
import time
import uuid
from datetime import datetime, timezone

import boto3
from botocore.config import Config
from botocore.exceptions import ClientError

NAMESPACE = uuid.UUID("6f1c3c2e-5d0a-4d5e-9a57-2b8a2b1d0d02")   # same namespace as S-06
SERVICE = "merchant-integration"
_cfg = Config(connect_timeout=2, read_timeout=3, retries={"max_attempts": 3, "mode": "standard"})
_sqs = boto3.client("sqs", config=_cfg)
_table = boto3.resource("dynamodb", config=_cfg).Table(os.environ.get("TRANSMISSION_TABLE", "transmissions"))


def log(level: str, event: str, **fields) -> None:
    print(json.dumps({"timestamp": datetime.now(timezone.utc).isoformat(), "level": level, "service": SERVICE,
                      "event": event, **fields}, default=str))


def metric(name: str, value: float = 1, unit: str = "Count") -> None:
    print(json.dumps({"_aws": {"Timestamp": int(time.time() * 1000), "CloudWatchMetrics": [{
        "Namespace": os.environ.get("METRICS_NAMESPACE", "DoorDashProto"), "Dimensions": [["Service"]],
        "Metrics": [{"Name": name, "Unit": unit}]}]}, "Service": SERVICE, name: value}))


def _event(event_type: str, order_id: str, payload: dict) -> dict:
    return {
        "event_id": str(uuid.uuid5(NAMESPACE, f"{order_id}:{event_type}:merchant")),
        "event_type": event_type,
        "aggregate_id": order_id,
        "occurred_at": datetime.now(timezone.utc).isoformat(),
        "schema_version": 1,
        "producer": "S-08",
        "payload": payload,
    }


def _call_merchant_pos(order: dict) -> tuple[str, str | None]:
    """Simulated POS transmission. Stores whose id starts with 'store-closed' reject."""
    time.sleep(random.uniform(0.05, 0.2))
    if order["store_id"].startswith("store-closed") or random.random() < float(os.environ.get("MERCHANT_REJECT_RATE", "0")):
        return "REJECTED", "store_closed"
    return "ACCEPTED", None


def _chaos() -> None:
    rate = float(os.environ.get("WORKER_FAIL_RATE", "0") or 0)
    if rate and random.random() < rate:
        raise RuntimeError("chaos: worker instance failed while processing")


def process(ev: dict) -> str:
    if ev.get("event_type") != "OrderCreated":
        return "ignored"
    order = ev["payload"]
    order_id = order["order_id"]
    _chaos()
    outcome, reason = _call_merchant_pos(order)
    item = {
        "order_id": order_id, "source_event_id": ev["event_id"], "store_id": order["store_id"],
        "outcome": outcome, "reason": reason or "", "transmitted_at": datetime.now(timezone.utc).isoformat(),
        "expires_at": int(time.time()) + 7 * 24 * 3600,
    }
    try:
        _table.put_item(Item=item, ConditionExpression="attribute_not_exists(order_id)")
        result = "transmitted"
    except ClientError as exc:
        if exc.response["Error"]["Code"] != "ConditionalCheckFailedException":
            raise
        item = _table.get_item(Key={"order_id": order_id}, ConsistentRead=True)["Item"]
        outcome, reason = item["outcome"], item.get("reason") or None
        result = "duplicate_reemitted"
    events = [_event("OrderTransmitted", order_id, {"store_id": order["store_id"]}),
              _event("MerchantOrderAccepted" if outcome == "ACCEPTED" else "MerchantOrderRejected", order_id,
                     {"store_id": order["store_id"], "reason": reason})]
    resp = _sqs.send_message_batch(QueueUrl=os.environ["INBOX_QUEUE_URL"], Entries=[{
        "Id": str(i), "MessageBody": json.dumps(e),
        "MessageAttributes": {"event_type": {"DataType": "String", "StringValue": e["event_type"]}},
    } for i, e in enumerate(events)])
    if resp.get("Failed"):
        raise RuntimeError(f"inbox publish failed: {resp['Failed']}")
    metric("MerchantTransmissions")
    log("INFO", "merchant_transmission", order_id=order_id, outcome=outcome, result=result)
    return result


def handler(event, context):
    failures = []
    for record in event.get("Records", []):
        try:
            result = process(json.loads(record["body"]))
            receive_count = int(record.get("attributes", {}).get("ApproximateReceiveCount", "1"))
            if result != "ignored" and receive_count > 1:
                log("INFO", "redelivery_processed", message_id=record["messageId"], receive_count=receive_count)
        except Exception as exc:  # noqa: BLE001 - retried by SQS, DLQ after maxReceiveCount
            failures.append({"itemIdentifier": record["messageId"]})
            log("ERROR", "processing_failed", message_id=record["messageId"], error=repr(exc))
    if failures:
        metric("WorkerFailures", len(failures))
    return {"batchItemFailures": failures}
