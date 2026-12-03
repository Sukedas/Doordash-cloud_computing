#### Evidence 0b — deployed resources and state after the drills, the F9 re-run and the F11 detector check (AWS CLI against Floci, region us-east-1)

_Captured 2026-12-03 15:41 UTC with `chaos/collect_evidence.sh`._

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
order_events 310	0

## RDS (status, AZ, secondary AZ, Multi-AZ)
available	us-east-1b	None	False
db.t3.micro	postgres	16	True	False	1

## DynamoDB merchant transmissions (item count, sample)
2762
000b51e8-a123-53d8-b7e3-a33c0cf14917	ACCEPTED	2026-12-03T15:18:08.153535+00:00
0029e7e5-0d6c-5fdc-b273-c794368161e6	ACCEPTED	2026-12-03T15:20:13.068983+00:00
0036cd2f-c64c-50ad-a24f-3ec339418310	ACCEPTED	2026-12-03T15:25:33.038873+00:00
None

## Order database statistics (admin function)
{"orders_by_status": {"CANCELLED": 1, "CONFIRMED": 2761}, "orders_total": 2762, "idempotency_keys": 2762, "duplicate_payment_intents": 0, "outbox_pending": 0, "outbox_published": 5524, "processed_events": 5524}

## Worker log excerpt (last 10 transmissions)
{"timestamp": "2026-12-03T15:17:24.010975+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "b8823288-ef3d-544c-8b29-6269a421fe53", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T15:17:24.185580+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "afe3980f-c00f-53fb-9821-e1b4db00e41c", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T15:17:24.308621+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "13e7c753-3aae-580b-adde-1c14bdd93c5d", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T15:17:25.035127+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "45cc7666-e48e-5ea1-9b39-44d7a7104448", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T15:17:27.030722+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "950d9bc1-a10f-500b-aa53-982f1f815a9c", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T15:17:27.225236+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "93867f69-3e8a-5adb-8836-6b0a46718d9f", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T15:17:27.337151+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "929c6953-36ea-5784-aa19-c8223ae1bdb0", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T15:17:27.456099+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "b249d6ac-91de-5a10-8c1e-053a1c7ceb93", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T15:17:27.940896+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "a516a3b7-2531-5caa-bc75-d176040572a3", "outcome": "ACCEPTED", "result":
{"timestamp": "2026-12-03T15:17:28.076592+00:00", "level": "INFO", "service": "merchant-integration", "event": "merchant_transmission", "order_id": "9b5e93f0-006d-5260-bcb6-19c551a4b14f", "outcome": "ACCEPTED", "result":
None

## Detection signal in the logs: rejected checkouts (event database_unavailable, order-api)
356

## CloudWatch alarms
dd-proto-merchant-orders-dlq-not-empty	OK	1796310668
dd-proto-db-unavailable	OK	1796309538
dd-proto-db-unavailable-logs	ALARM	1796312408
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

## Alarm transitions to ALARM (history)
1796312408.156	dd-proto-db-unavailable-logs	Alarm updated from OK to ALARM
1796310608.156	dd-proto-merchant-orders-dlq-not-empty	Alarm updated from OK to ALARM
(Floci emulates the AWS/SQS queue metrics, so queue alarms fire, but it publishes no AWS/Lambda,
 API Gateway, RDS or EMF custom metrics: alarms on those see missing data and stay OK.)
```
