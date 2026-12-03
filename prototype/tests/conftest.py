"""Test fixtures: a real PostgreSQL (DB_HOST/DB_PORT/DB_USER/DB_PASSWORD env vars, e.g. the
CI service container) and moto-mocked SQS + DynamoDB."""
import importlib
import json
import os
import sys
import uuid
from pathlib import Path

import boto3
import pytest
from moto import mock_aws

ROOT = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(ROOT / "src" / "order_service"), str(ROOT / "src" / "merchant_worker")]

os.environ.setdefault("AWS_DEFAULT_REGION", "us-east-1")
os.environ.setdefault("AWS_ACCESS_KEY_ID", "testing")
os.environ.setdefault("AWS_SECRET_ACCESS_KEY", "testing")
os.environ.setdefault("DB_HOST", "127.0.0.1")
os.environ.setdefault("DB_PORT", "5432")
os.environ.setdefault("DB_USER", "postgres")
os.environ.setdefault("DB_PASSWORD", "postgres")
os.environ.setdefault("DB_NAME", "orders_test")
os.environ["DB_SSL"] = "disable"
os.environ["PAYMENT_LATENCY_MS"] = "0"
os.environ["CHAOS_MODE"] = "none"


class Ctx:
    aws_request_id = "test-request"

    @staticmethod
    def get_remaining_time_in_millis():
        return 100


@pytest.fixture()
def aws():
    with mock_aws():
        sqs = boto3.client("sqs")
        merchant = sqs.create_queue(QueueName="merchant-orders")["QueueUrl"]
        inbox = sqs.create_queue(QueueName="order-events-inbox")["QueueUrl"]
        order_events = sqs.create_queue(QueueName="order-events")["QueueUrl"]
        ddb = boto3.client("dynamodb")
        ddb.create_table(TableName="transmissions", BillingMode="PAY_PER_REQUEST",
                         AttributeDefinitions=[{"AttributeName": "order_id", "AttributeType": "S"}],
                         KeySchema=[{"AttributeName": "order_id", "KeyType": "HASH"}])
        os.environ.update(MERCHANT_QUEUE_URL=merchant, INBOX_QUEUE_URL=inbox, ORDER_EVENTS_QUEUE_URL=order_events,
                          TRANSMISSION_TABLE="transmissions")
        yield {"sqs": sqs, "merchant": merchant, "inbox": inbox, "order_events": order_events}


@pytest.fixture()
def svc(aws):
    """Order-service modules bound to a clean database and the mocked AWS."""
    import db
    import handlers
    db.reset()
    handlers._sqs = None
    handlers.admin_handler({"action": "migrate"})
    db.query("SELECT 1")
    con = db.connect()
    con.run("TRUNCATE order_items, order_state_history, idempotency_keys, outbox, processed_events, orders")
    yield handlers
    db.reset()


@pytest.fixture()
def worker(aws):
    import handler
    return importlib.reload(handler)          # bind the module-level clients to moto


def api(handlers, method, path, body=None, key=None, path_params=None, query=None):
    event = {"requestContext": {"http": {"method": method}}, "rawPath": path,
             "headers": {"Idempotency-Key": key} if key else {}, "pathParameters": path_params,
             "queryStringParameters": query, "body": json.dumps(body) if body is not None else None}
    resp = handlers.api_handler(event, Ctx())
    return resp["statusCode"], resp["headers"], json.loads(resp["body"])


def order_body(store="store-001", token="tok_visa"):
    return {"consumer_id": "consumer-42", "store_id": store, "payment_method_token": token,
            "delivery_address": {"line1": "Cra 7 # 40-62", "city": "Bogota"},
            "items": [{"item_id": "burger", "name": "Burger", "quantity": 2, "unit_price_cents": 1250},
                      {"item_id": "fries", "name": "Fries", "quantity": 1, "unit_price_cents": 450}]}


def new_key():
    return "test-" + uuid.uuid4().hex[:20]


def drain(sqs, url):
    out = []
    while True:
        msgs = sqs.receive_message(QueueUrl=url, MaxNumberOfMessages=10, AttributeNames=["All"]).get("Messages", [])
        if not msgs:
            return out
        for m in msgs:
            out.append({"messageId": m["MessageId"], "body": m["Body"], "attributes": m.get("Attributes", {})})
            sqs.delete_message(QueueUrl=url, ReceiptHandle=m["ReceiptHandle"])
