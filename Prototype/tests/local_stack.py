#!/usr/bin/env python3
"""Local emulation of the vertical slice for development (no AWS account needed).

Runs the real handlers behind a tiny HTTP server (API Gateway payload v2), with SQS and
DynamoDB mocked by moto in-process and a local PostgreSQL. Background threads play the role
of the Lambda SQS pollers and of the EventBridge schedule that triggers the outbox relay.

    DB_HOST=127.0.0.1 DB_USER=postgres DB_PASSWORD=postgres DB_NAME=orders_test \
        python tests/local_stack.py --port 8080
    API_URL=http://127.0.0.1:8080 EVIDENCE_DIR=/tmp/evidence python client/demo_flow.py
"""
import argparse
import json
import os
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse

ROOT = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(ROOT / "src" / "order_service"), str(ROOT / "src" / "merchant_worker")]
for k, v in {"AWS_DEFAULT_REGION": "us-east-1", "AWS_ACCESS_KEY_ID": "local", "AWS_SECRET_ACCESS_KEY": "local",
             "DB_SSL": "disable", "PAYMENT_LATENCY_MS": "120"}.items():
    os.environ.setdefault(k, v)

from moto import mock_aws  # noqa: E402

mock = mock_aws()
mock.start()
import boto3  # noqa: E402

sqs = boto3.client("sqs")
os.environ["MERCHANT_QUEUE_URL"] = sqs.create_queue(QueueName="merchant-orders", Attributes={"VisibilityTimeout": "30"})["QueueUrl"]
os.environ["INBOX_QUEUE_URL"] = sqs.create_queue(QueueName="order-inbox", Attributes={"VisibilityTimeout": "5"})["QueueUrl"]
os.environ["TRANSMISSION_TABLE"] = "transmissions"
boto3.client("dynamodb").create_table(
    TableName="transmissions", BillingMode="PAY_PER_REQUEST",
    AttributeDefinitions=[{"AttributeName": "order_id", "AttributeType": "S"}],
    KeySchema=[{"AttributeName": "order_id", "KeyType": "HASH"}])

import handler as worker  # noqa: E402
import handlers  # noqa: E402

LOCK = threading.Lock()   # one DB connection per "execution environment": serialise handler calls


class Ctx:
    aws_request_id = "local"

    @staticmethod
    def get_remaining_time_in_millis():
        return 10_000


class Api(BaseHTTPRequestHandler):
    def _handle(self, method):
        url = urlparse(self.path)
        length = int(self.headers.get("content-length") or 0)
        event = {"requestContext": {"http": {"method": method}}, "rawPath": url.path,
                 "headers": dict(self.headers), "body": self.rfile.read(length).decode() if length else None,
                 "queryStringParameters": {k: v[0] for k, v in parse_qs(url.query).items()} or None,
                 "pathParameters": {"orderId": url.path.rsplit("/", 1)[-1]} if url.path.startswith("/v1/orders/") else None}
        try:
            with LOCK:
                resp = handlers.api_handler(event, Ctx())
        except Exception as exc:  # noqa: BLE001 - what API Gateway returns for a crashed function
            resp = {"statusCode": 500, "headers": {"content-type": "application/json"},
                    "body": json.dumps({"message": "Internal Server Error", "detail": str(exc)})}
        body = resp["body"].encode()
        self.send_response(resp["statusCode"])
        for k, v in resp["headers"].items():
            self.send_header(k, v)
        self.send_header("content-length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        self._handle("GET")

    def do_POST(self):
        self._handle("POST")

    def log_message(self, *args):
        pass


def poller(queue_env: str, fn, batch: int):
    url = os.environ[queue_env]
    while True:
        msgs = sqs.receive_message(QueueUrl=url, MaxNumberOfMessages=batch, WaitTimeSeconds=1,
                                   AttributeNames=["All"]).get("Messages", [])
        if not msgs:
            continue
        records = [{"messageId": m["MessageId"], "body": m["Body"], "attributes": m.get("Attributes", {})} for m in msgs]
        with LOCK:
            failed = {f["itemIdentifier"] for f in fn({"Records": records}, Ctx())["batchItemFailures"]}
        for m in msgs:
            if m["MessageId"] not in failed:
                sqs.delete_message(QueueUrl=url, ReceiptHandle=m["ReceiptHandle"])


def relay(every: float):
    while True:
        time.sleep(every)
        with LOCK:
            handlers.relay_handler({}, Ctx())


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=8080)
    args = ap.parse_args()
    handlers.admin_handler({"action": "migrate"})
    threading.Thread(target=poller, args=("MERCHANT_QUEUE_URL", worker.handler, 5), daemon=True).start()
    threading.Thread(target=poller, args=("INBOX_QUEUE_URL", handlers.events_handler, 10), daemon=True).start()
    threading.Thread(target=relay, args=(10,), daemon=True).start()
    print(f"Local slice on http://127.0.0.1:{args.port}", flush=True)
    ThreadingHTTPServer(("127.0.0.1", args.port), Api).serve_forever()


if __name__ == "__main__":
    main()
