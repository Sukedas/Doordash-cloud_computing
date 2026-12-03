# ------------------------------------------------------------------------ Lambda functions
data "aws_iam_role" "lab" {
  name = var.lab_role_name
}

data "archive_file" "order_service" {
  type        = "zip"
  source_dir  = "${var.build_dir}/order_service"
  output_path = "${var.build_dir}/order_service.zip"
}

data "archive_file" "merchant_worker" {
  type        = "zip"
  source_dir  = "${var.build_dir}/merchant_worker"
  output_path = "${var.build_dir}/merchant_worker.zip"
}

locals {
  order_functions = {
    order-api    = { handler = "handlers.api_handler", timeout = 10, memory = 512, description = "S-06 Order API (POST/GET /v1/orders)" }
    order-events = { handler = "handlers.events_handler", timeout = 20, memory = 256, description = "S-06 consumer of merchant.events" }
    outbox-relay = { handler = "handlers.relay_handler", timeout = 30, memory = 256, description = "S-06 transactional-outbox relay" }
    order-admin  = { handler = "handlers.admin_handler", timeout = 60, memory = 256, description = "S-06 migrate / stats / verify" }
  }

  order_env = {
    SERVICE_NAME           = "order-service"
    METRICS_NAMESPACE      = "DoorDashProto"
    DB_HOST                = aws_db_instance.orders.address
    DB_PORT                = tostring(aws_db_instance.orders.port)
    DB_NAME                = aws_db_instance.orders.db_name
    DB_USER                = aws_db_instance.orders.username
    DB_PASSWORD            = random_password.db.result # lab simplification: production uses Secrets Manager (D3 §8.2)
    DB_SSL                 = var.db_ssl
    DB_TIMEOUT_SECONDS     = "3"
    MERCHANT_QUEUE_URL     = aws_sqs_queue.merchant_orders.url
    ORDER_EVENTS_QUEUE_URL = aws_sqs_queue.order_events.url
    PAYMENT_LATENCY_MS     = "120"
    RETRY_AFTER_SECONDS    = "5"
    CHAOS_MODE             = "none"
    CHAOS_RATE             = "0"
  }
}

resource "aws_cloudwatch_log_group" "order" {
  for_each          = local.order_functions
  name              = "/aws/lambda/${var.project}-${each.key}"
  retention_in_days = var.log_retention_days
}

resource "aws_lambda_function" "order" {
  for_each         = local.order_functions
  function_name    = "${var.project}-${each.key}"
  description      = each.value.description
  role             = data.aws_iam_role.lab.arn
  runtime          = "python3.12"
  architectures    = ["x86_64"]
  handler          = each.value.handler
  timeout          = each.value.timeout
  memory_size      = each.value.memory
  filename         = data.archive_file.order_service.output_path
  source_code_hash = data.archive_file.order_service.output_base64sha256

  vpc_config {
    subnet_ids         = aws_subnet.app[*].id
    security_group_ids = [aws_security_group.lambda.id]
  }

  environment {
    variables = local.order_env
  }

  tracing_config {
    mode = var.lambda_tracing_mode
  }

  # The chaos scripts change CHAOS_* and the subnet list at run time and restore them afterwards.
  lifecycle {
    ignore_changes = [environment[0].variables["CHAOS_MODE"], environment[0].variables["CHAOS_RATE"]]
  }

  depends_on = [aws_cloudwatch_log_group.order]
  tags       = { Service = "S-06" }
}

resource "aws_cloudwatch_log_group" "worker" {
  name              = "/aws/lambda/${var.project}-merchant-worker"
  retention_in_days = var.log_retention_days
}

# S-08 does not touch RDS, so it runs outside the VPC (no ENIs, no endpoint needed).
resource "aws_lambda_function" "merchant_worker" {
  function_name    = "${var.project}-merchant-worker"
  description      = "S-08 Merchant Integration worker"
  role             = data.aws_iam_role.lab.arn
  runtime          = "python3.12"
  architectures    = ["x86_64"]
  handler          = "handler.handler"
  timeout          = 5
  memory_size      = 256
  filename         = data.archive_file.merchant_worker.output_path
  source_code_hash = data.archive_file.merchant_worker.output_base64sha256

  environment {
    variables = {
      METRICS_NAMESPACE    = "DoorDashProto"
      TRANSMISSION_TABLE   = aws_dynamodb_table.transmissions.name
      INBOX_QUEUE_URL      = aws_sqs_queue.order_inbox.url
      MERCHANT_REJECT_RATE = "0"
      WORKER_FAIL_RATE     = "0"
    }
  }

  tracing_config {
    mode = var.lambda_tracing_mode
  }

  lifecycle {
    ignore_changes = [environment[0].variables["WORKER_FAIL_RATE"]]
  }

  depends_on = [aws_cloudwatch_log_group.worker]
  tags       = { Service = "S-08" }
}

# --------------------------------------------------------------- event sources (D3 §6.3)
resource "aws_lambda_event_source_mapping" "merchant_orders" {
  event_source_arn                   = aws_sqs_queue.merchant_orders.arn
  function_name                      = aws_lambda_function.merchant_worker.arn
  batch_size                         = 5
  maximum_batching_window_in_seconds = 1
  function_response_types            = ["ReportBatchItemFailures"]

  scaling_config {
    maximum_concurrency = var.worker_max_concurrency
  }
}

resource "aws_lambda_event_source_mapping" "order_inbox" {
  event_source_arn                   = aws_sqs_queue.order_inbox.arn
  function_name                      = aws_lambda_function.order["order-events"].arn
  batch_size                         = 10
  maximum_batching_window_in_seconds = 1
  function_response_types            = ["ReportBatchItemFailures"]

  scaling_config {
    maximum_concurrency = var.consumer_max_concurrency
  }
}

# ------------------------------------------------------ outbox relay schedule (EventBridge)
resource "aws_cloudwatch_event_rule" "relay" {
  name                = "${var.project}-outbox-relay"
  description         = "Publishes outbox rows left behind by a failed best-effort publish (ADR-05)"
  schedule_expression = "rate(1 minute)"
}

resource "aws_cloudwatch_event_target" "relay" {
  rule = aws_cloudwatch_event_rule.relay.name
  arn  = aws_lambda_function.order["outbox-relay"].arn
}

resource "aws_lambda_permission" "relay" {
  statement_id  = "AllowEventBridge"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.order["outbox-relay"].function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.relay.arn
}

# ------------------------------------------------------------- schema migration at apply
resource "aws_lambda_invocation" "migrate" {
  function_name = aws_lambda_function.order["order-admin"].function_name
  input         = jsonencode({ action = "migrate" })

  triggers = {
    schema = filesha256("${path.module}/../src/order_service/schema.sql")
    db     = aws_db_instance.orders.id
  }
}
