#### Evidence 0a — deployed resources and state before the drills (AWS CLI against Floci, region us-east-1)

_Captured 2026-12-03 15:03 UTC with `chaos/collect_evidence.sh`._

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

## RDS (status, AZ, secondary AZ, Multi-AZ)
available	us-east-1b	None	False
db.t3.micro	postgres	16	True	False	1

## DynamoDB merchant transmissions (item count, sample)
312
0093681b-ecce-50e8-ae9f-71afaf6b56a7	ACCEPTED	2026-12-03T15:02:16.430015+00:00
016729cd-bfa5-5341-a6c9-fc7f0106c09e	ACCEPTED	2026-12-03T15:02:05.976941+00:00
0343c37a-85d3-5f17-a450-f24ca9442dff	ACCEPTED	2026-12-03T15:02:00.628475+00:00
None

## Order database statistics (admin function)
{"orders_by_status": {"CANCELLED": 1, "CONFIRMED": 311}, "orders_total": 312, "idempotency_keys": 312, "duplicate_payment_intents": 0, "outbox_pending": 0, "outbox_published": 624, "processed_events": 624}

## Worker log excerpt (last 10 transmissions)
{"timestamp": "2026-12-03T15:00:51.543769+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "8cfa4c36-59d5-567a-94b6-4c9520018ef8", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T15:00:56.010636+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "b37573f4-6415-5111-ab03-b7514a2faf8c", "outcome": "REJECTED", "result":
{"timestamp": "2026-12-03T15:01:21.932554+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "a52d596c-7d48-5dab-b2f9-6db308f0bd53", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T15:01:21.990842+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "0c9ddf92-9940-5bc0-8a27-680d614da6bf", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T15:01:22.064784+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "f00f9d26-779c-5e23-8a55-487c774c736a", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T15:01:22.245872+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "d8f57d0c-2707-5b90-963a-8c4d43d3ebaf", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T15:01:22.439838+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "bc0fd75b-4d1c-50cb-8f09-7a6598dc5d32", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T15:01:23.041631+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "f11b8fbe-ce39-59c2-9105-22c575944944", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T15:01:23.199615+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "1e5bf218-a5f1-5996-aa47-2c14a73ad2d2", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T15:01:23.397890+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "78be0e11-401b-520e-a8fd-c08b619bd15d", "outcome": "ACCEPTED", "result":
None

## CloudWatch alarms
dd-proto-merchant-orders-dlq-not-empty	OK	1796309568
dd-proto-db-unavailable	OK	1796309538
dd-proto-order-admin-errors	OK	1796309948
dd-proto-rds-cpu	INSUFFICIENT_DATA	1796309920
dd-proto-order-events-errors	OK	1796309948
dd-proto-outbox-relay-errors	OK	1796309948
dd-proto-order-api-errors	OK	1796309948
dd-proto-order-inbox-dlq-not-empty	OK	1796309568
dd-proto-api-5xx	OK	1796309538
dd-proto-merchant-queue-age	OK	1796309588
dd-proto-merchant-worker-errors	OK	1796309948
dd-proto-api-p95-latency	INSUFFICIENT_DATA	1796309534
dd-proto-outbox-backlog	OK	1796309538
```
