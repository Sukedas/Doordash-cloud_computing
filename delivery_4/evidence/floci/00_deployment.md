#### Evidence 0 — deployed resources (AWS CLI, region us-east-1)

_Captured 2026-12-03 17:47 UTC with `chaos/collect_evidence.sh`._

```text
## Caller identity
000000000000	arn:aws:iam::000000000000:root

## API Gateway routes
POST /v1/orders	GET /v1/orders/{orderId}	GET /health

## Lambda functions (runtime, memory, timeout, VPC subnets)
dd-proto-merchant-worker	python3.12	256	5	0
dd-proto-order-admin	python3.12	256	60	2
dd-proto-order-api	python3.12	512	10	2
dd-proto-order-events	python3.12	256	20	2
dd-proto-outbox-relay	python3.12	256	30	2

## SQS event source mappings
arn:aws:lambda:us-east-1:000000000000:function:dd-proto-merchant-worker	arn:aws:sqs:us-east-1:000000000000:dd-proto-merchant-orders	5	Enabled	ReportBatchItemFailures
arn:aws:lambda:us-east-1:000000000000:function:dd-proto-order-events	arn:aws:sqs:us-east-1:000000000000:dd-proto-order-inbox	10	Enabled	ReportBatchItemFailures

## Queues (visible / in flight)
merchant_orders 0	0
merchant_orders_dlq 0	0
order_inbox 0	0
order_inbox_dlq 0	0
order_events 4310	0

## RDS (status, AZ, secondary AZ, Multi-AZ)
available	us-east-1a	None	False
db.t3.micro	postgres	16	True	False	1

## DynamoDB merchant transmissions (item count, sample)
4310
00082c5f-882e-50ee-844b-5b2f38443b0e	ACCEPTED	2026-12-03T17:21:48.475380+00:00
001dceda-66e9-5e81-8eda-3db6bff2b3f8	ACCEPTED	2026-12-03T17:42:36.629417+00:00
002ef314-d4bd-5a3f-816f-9ee07342ec00	ACCEPTED	2026-12-03T17:10:07.522840+00:00
None

## Order database statistics (admin function)
{"orders_by_status": {"CANCELLED": 1, "CONFIRMED": 4309}, "orders_total": 4310, "idempotency_keys": 4310, "duplicate_payment_intents": 0, "outbox_pending": 0, "outbox_published": 8620, "processed_events": 8620}

## Worker log excerpt (last 10 transmissions)
{"timestamp": "2026-12-03T17:30:21.383289+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "1600e00c-8e5f-586d-8b28-ce3f6a1f2bab", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T17:30:21.495426+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "6d475745-5b58-52a8-8c07-0721cc25bc5e", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T17:30:21.622009+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "57b0d1f1-547e-5c6c-8537-b87538bb5d3f", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T17:30:21.814276+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "cbac2175-e497-5bee-a99d-8dd48f6accd9", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T17:30:21.965311+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "033d5279-1954-5087-b1aa-40d65db5ff07", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T17:30:23.501409+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "9904f40e-373e-5a27-b863-eff68777f3cb", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T17:30:23.593995+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "d114607e-8561-5bc4-841f-ed297eb90619", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T17:30:23.800387+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "624aa017-7b4b-5b30-a796-fb72d0b7f51d", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T17:30:23.897690+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "a3f5bce6-3017-588a-a468-676861856d05", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T17:30:24.090927+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "aa03b3fb-8d76-5c8f-9dc8-7ddd2384edd7", "outcome": "ACCEPTED", "result":
None

## Detection signal in the logs: rejected checkouts (event database_unavailable, order-api)
351

## CloudWatch alarms
dd-proto-merchant-orders-dlq-not-empty	OK	2026-12-03T11:52:27-05:00
dd-proto-db-unavailable	OK	2026-12-03T11:52:07-05:00
dd-proto-db-unavailable-logs	OK	2026-12-03T12:42:07-05:00
dd-proto-order-admin-errors	OK	2026-12-03T11:53:57-05:00
dd-proto-rds-cpu	INSUFFICIENT_DATA	2026-12-03T11:53:31-05:00
dd-proto-order-events-errors	OK	2026-12-03T11:53:57-05:00
dd-proto-order-api-errors	OK	2026-12-03T11:53:57-05:00
dd-proto-outbox-relay-errors	OK	2026-12-03T11:53:57-05:00
dd-proto-order-inbox-dlq-not-empty	OK	2026-12-03T11:52:27-05:00
dd-proto-api-5xx	OK	2026-12-03T11:52:07-05:00
dd-proto-merchant-queue-age	OK	2026-12-03T11:52:57-05:00
dd-proto-merchant-worker-errors	OK	2026-12-03T11:53:57-05:00
dd-proto-api-p95-latency	INSUFFICIENT_DATA	2026-12-03T11:51:59-05:00
dd-proto-outbox-backlog	OK	2026-12-03T11:52:07-05:00

## Alarm transitions to ALARM (history)
2026-12-03T12:38:07.511000-05:00	dd-proto-db-unavailable-logs	Alarm updated from OK to ALARM
2026-12-03T12:31:07.544000-05:00	dd-proto-db-unavailable-logs	Alarm updated from OK to ALARM
2026-12-03T12:14:07.625000-05:00	dd-proto-db-unavailable-logs	Alarm updated from OK to ALARM
2026-12-03T12:07:07.660000-05:00	dd-proto-db-unavailable-logs	Alarm updated from OK to ALARM
(Floci emulates the AWS/SQS queue metrics, so queue alarms fire, but it publishes no AWS/Lambda,
 API Gateway, RDS or EMF custom metrics: alarms on those see missing data and stay OK.)
```
