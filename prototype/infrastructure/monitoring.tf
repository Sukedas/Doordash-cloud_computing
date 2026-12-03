# ------------------------------------------------ Detection for Scenarios A, B, C (D3 §7.2)
resource "aws_sns_topic" "alarms" {
  name = "${var.project}-alarms"
}

resource "aws_sns_topic_subscription" "email" {
  count     = var.alarm_email == "" ? 0 : 1
  topic_arn = aws_sns_topic.alarms.arn
  protocol  = "email"
  endpoint  = var.alarm_email
}

locals {
  alarm_actions = [aws_sns_topic.alarms.arn]
  lambda_names  = merge({ for k, f in aws_lambda_function.order : k => f.function_name }, { merchant-worker = aws_lambda_function.merchant_worker.function_name })
  dlqs          = { merchant-orders = aws_sqs_queue.merchant_orders_dlq.name, order-inbox = aws_sqs_queue.order_inbox_dlq.name }
}

resource "aws_cloudwatch_metric_alarm" "api_5xx" {
  alarm_name          = "${var.project}-api-5xx"
  alarm_description   = "Checkout errors at the edge (Scenarios A and C)"
  namespace           = "AWS/ApiGateway"
  metric_name         = "5xx"
  dimensions          = { ApiId = aws_apigatewayv2_api.http.id, Stage = "$default" }
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 5
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "api_latency" {
  alarm_name          = "${var.project}-api-p95-latency"
  alarm_description   = "Checkout p95 above the NFR-07 target of 1.5 s"
  namespace           = "AWS/ApiGateway"
  metric_name         = "Latency"
  dimensions          = { ApiId = aws_apigatewayv2_api.http.id, Stage = "$default" }
  extended_statistic  = "p95"
  period              = 60
  evaluation_periods  = 3
  threshold           = 1500
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "lambda_errors" {
  for_each            = local.lambda_names
  alarm_name          = "${var.project}-${each.key}-errors"
  alarm_description   = "Function errors (instance failure, Scenario A)"
  namespace           = "AWS/Lambda"
  metric_name         = "Errors"
  dimensions          = { FunctionName = each.value }
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "dlq_not_empty" {
  for_each            = local.dlqs
  alarm_name          = "${var.project}-${each.key}-dlq-not-empty"
  alarm_description   = "Messages parked in the DLQ need redrive (no message is ever dropped)"
  namespace           = "AWS/SQS"
  metric_name         = "ApproximateNumberOfMessagesVisible"
  dimensions          = { QueueName = each.value }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "merchant_queue_age" {
  alarm_name          = "${var.project}-merchant-queue-age"
  alarm_description   = "Worker not keeping up or unavailable (backlog older than 2 minutes)"
  namespace           = "AWS/SQS"
  metric_name         = "ApproximateAgeOfOldestMessage"
  dimensions          = { QueueName = aws_sqs_queue.merchant_orders.name }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 2
  threshold           = 120
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "db_unavailable" {
  alarm_name          = "${var.project}-db-unavailable"
  alarm_description   = "S-06 cannot reach the order database (Scenario C)"
  namespace           = "DoorDashProto"
  metric_name         = "DbUnavailable"
  dimensions          = { Service = "order-service" }
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions
}

# Second, independent detector for Scenario C (finding F11): count the structured log events themselves,
# so detection does not depend on the EMF metric pipeline alone.
resource "aws_cloudwatch_log_metric_filter" "db_unavailable_logs" {
  name           = "${var.project}-db-unavailable-logs"
  log_group_name = aws_cloudwatch_log_group.order["order-api"].name
  pattern        = "{ $.event = \"database_unavailable\" }"
  metric_transformation {
    name          = "DbUnavailableLogEvents"
    namespace     = "DoorDashProto"
    value         = "1"
    default_value = "0"
  }
}

resource "aws_cloudwatch_metric_alarm" "db_unavailable_logs" {
  alarm_name          = "${var.project}-db-unavailable-logs"
  alarm_description   = "database_unavailable log events from order-api (log-based twin of db-unavailable)"
  namespace           = "DoorDashProto"
  metric_name         = "DbUnavailableLogEvents"
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "outbox_backlog" {
  alarm_name          = "${var.project}-outbox-backlog"
  alarm_description   = "Unpublished outbox rows (relay or SQS endpoint problem)"
  namespace           = "DoorDashProto"
  metric_name         = "OutboxPending"
  dimensions          = { Service = "order-service" }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 3
  threshold           = 20
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "rds_cpu" {
  alarm_name          = "${var.project}-rds-cpu"
  namespace           = "AWS/RDS"
  metric_name         = "CPUUtilization"
  dimensions          = { DBInstanceIdentifier = aws_db_instance.orders.identifier }
  statistic           = "Average"
  period              = 60
  evaluation_periods  = 5
  threshold           = 80
  comparison_operator = "GreaterThanThreshold"
  alarm_actions       = local.alarm_actions
}

resource "aws_cloudwatch_dashboard" "slice" {
  dashboard_name = "${var.project}-place-order"
  dashboard_body = jsonencode({
    widgets = [
      { type = "metric", x = 0, y = 0, width = 12, height = 6, properties = {
        title = "Edge: requests, 4xx, 5xx", region = var.region, stat = "Sum", period = 60,
        metrics = [["AWS/ApiGateway", "Count", "ApiId", aws_apigatewayv2_api.http.id, "Stage", "$default"],
        [".", "4xx", ".", ".", ".", "."], [".", "5xx", ".", ".", ".", "."]] } },
      { type = "metric", x = 12, y = 0, width = 12, height = 6, properties = {
        title = "Edge latency p50/p95 (ms)", region = var.region, period = 60,
        metrics = [["AWS/ApiGateway", "Latency", "ApiId", aws_apigatewayv2_api.http.id, "Stage", "$default", { stat = "p50" }],
        ["...", { stat = "p95" }]] } },
      { type = "metric", x = 0, y = 6, width = 12, height = 6, properties = {
        title = "Queues: visible / in flight / DLQ", region = var.region, stat = "Maximum", period = 60,
        metrics = [["AWS/SQS", "ApproximateNumberOfMessagesVisible", "QueueName", aws_sqs_queue.merchant_orders.name],
          [".", "ApproximateNumberOfMessagesNotVisible", ".", "."],
          [".", "ApproximateNumberOfMessagesVisible", ".", aws_sqs_queue.merchant_orders_dlq.name],
          [".", "ApproximateNumberOfMessagesVisible", ".", aws_sqs_queue.order_inbox.name],
        [".", "ApproximateNumberOfMessagesVisible", ".", aws_sqs_queue.order_inbox_dlq.name]] } },
      { type = "metric", x = 12, y = 6, width = 12, height = 6, properties = {
        title = "Order service signals", region = var.region, stat = "Sum", period = 60,
        metrics = [["DoorDashProto", "OrdersCreated", "Service", "order-service"],
          [".", "OrderReplays", ".", "."], [".", "DbUnavailable", ".", "."],
          [".", "OutboxPending", ".", ".", { stat = "Maximum" }],
        [".", "MerchantTransmissions", ".", "merchant-integration"]] } },
      { type = "metric", x = 0, y = 12, width = 24, height = 6, properties = {
        title = "Lambda errors and throttles", region = var.region, stat = "Sum", period = 60,
        metrics = concat(
          [for n in values(local.lambda_names) : ["AWS/Lambda", "Errors", "FunctionName", n]],
        [["AWS/Lambda", "Throttles", "FunctionName", aws_lambda_function.merchant_worker.function_name]]) } },
    ]
  })
}
