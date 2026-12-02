"""Structured JSON logs and CloudWatch Embedded Metric Format (EMF) metrics.

EMF metrics are extracted by CloudWatch Logs, so no PutMetricData permission and no
VPC endpoint is needed (LabRole-friendly, D3 section 7.1 log schema).
"""
from __future__ import annotations

import json
import os
import time
from datetime import date, datetime, timezone
from decimal import Decimal
from uuid import UUID

SERVICE = os.environ.get("SERVICE_NAME", "order-service")
NAMESPACE = os.environ.get("METRICS_NAMESPACE", "DoorDashProto")


def to_jsonable(value):
    if isinstance(value, (datetime, date)):
        return value.isoformat()
    if isinstance(value, UUID):
        return str(value)
    if isinstance(value, Decimal):
        return float(value)
    if isinstance(value, dict):
        return {k: to_jsonable(v) for k, v in value.items()}
    if isinstance(value, (list, tuple)):
        return [to_jsonable(v) for v in value]
    return value


def log(level: str, event: str, **fields) -> None:
    record = {"timestamp": datetime.now(timezone.utc).isoformat(), "level": level, "service": SERVICE,
              "region": os.environ.get("AWS_REGION", "local"), "event": event, **to_jsonable(fields)}
    print(json.dumps(record, default=str))


def metric(name: str, value: float = 1, unit: str = "Count", **dimensions) -> None:
    dims = {"Service": SERVICE, **dimensions}
    print(json.dumps({
        "_aws": {
            "Timestamp": int(time.time() * 1000),
            "CloudWatchMetrics": [{"Namespace": NAMESPACE, "Dimensions": [list(dims.keys())],
                                   "Metrics": [{"Name": name, "Unit": unit}]}],
        },
        **dims,
        name: value,
    }))
