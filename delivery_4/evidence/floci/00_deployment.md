#### Evidence 0 — deployed resources (AWS CLI, region us-east-1)

_Captured 2026-12-03 17:22 UTC with `chaos/collect_evidence.sh`._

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
order_events 2451	0

## RDS (status, AZ, secondary AZ, Multi-AZ)
available	us-east-1a	None	False
db.t3.micro	postgres	16	True	False	1

## DynamoDB merchant transmissions (item count, sample)
2451
00082c5f-882e-50ee-844b-5b2f38443b0e	ACCEPTED	2026-12-03T17:21:48.475380+00:00
002ef314-d4bd-5a3f-816f-9ee07342ec00	ACCEPTED	2026-12-03T17:10:07.522840+00:00
003d7b56-b143-5074-baab-4c0b1978f783	ACCEPTED	2026-12-03T16:54:29.709812+00:00
None

## Order database statistics (admin function)
{"orders_by_status": {"CANCELLED": 1, "CONFIRMED": 2450}, "orders_total": 2451, "idempotency_keys": 2451, "duplicate_payment_intents": 0, "outbox_pending": 0, "outbox_published": 4902, "processed_events": 4902}

## Worker log excerpt (last 10 transmissions)
{"timestamp": "2026-12-03T17:06:38.615808+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "7b507202-4e94-5b4a-9201-028ca2553e21", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T17:06:38.813071+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "c3e0fade-6c48-5f80-b401-cba5f6c745ab", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T17:06:38.952991+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "9bc2c1b8-6153-5770-a0c2-749694f4365c", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T17:06:39.039413+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "4926a0c2-1348-51aa-abdc-8d14398cad95", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T17:06:39.184855+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "4ed0934c-b17a-50cf-8aff-fc95e72d90d1", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T17:06:40.527713+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "42495bf2-8604-5b24-8c19-677d4450c25c", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T17:06:40.597770+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "2ff09baf-a839-515f-8f7b-96bae798084a", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T17:06:40.698376+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "980e0c2c-9aaa-5213-978b-83d21eafd665", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T17:06:40.793318+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "9dbf4356-25ab-55ad-a517-6f79e0a354e5", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T17:06:42.547791+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "98b2de0b-3a7d-548f-b57b-1f4c42567fd8", "outcome": "ACCEPTED", "result":
None

## Detection signal in the logs: rejected checkouts (event database_unavailable, order-api)
344

## CloudWatch alarms
dd-proto-merchant-orders-dlq-not-empty	OK	2026-12-03T11:52:27-05:00
dd-proto-db-unavailable	OK	2026-12-03T11:52:07-05:00
dd-proto-db-unavailable-logs	OK	2026-12-03T12:18:07-05:00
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
2026-12-03T12:14:07.625000-05:00	dd-proto-db-unavailable-logs	Alarm updated from OK to ALARM
2026-12-03T12:07:07.660000-05:00	dd-proto-db-unavailable-logs	Alarm updated from OK to ALARM
(Floci emulates the AWS/SQS queue metrics, so queue alarms fire, but it publishes no AWS/Lambda,
 API Gateway, RDS or EMF custom metrics: alarms on those see missing data and stay OK.)
```
