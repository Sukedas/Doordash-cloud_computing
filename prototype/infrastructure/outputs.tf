output "region" {
  value = var.region
}

output "api_id" {
  description = "HTTP API id (used by the evidence scripts; on Floci the invoke URL is built from it)"
  value       = aws_apigatewayv2_api.http.id
}

output "api_url" {
  description = "Base URL of the HTTP API"
  value       = aws_apigatewayv2_api.http.api_endpoint
}

output "functions" {
  value = merge({ for k, f in aws_lambda_function.order : k => f.function_name },
  { merchant-worker = aws_lambda_function.merchant_worker.function_name })
}

output "app_subnets" {
  value = { for s in aws_subnet.app : s.availability_zone => s.id }
}

output "lambda_security_group" {
  value = aws_security_group.lambda.id
}

output "queues" {
  value = {
    merchant_orders     = aws_sqs_queue.merchant_orders.url
    merchant_orders_dlq = aws_sqs_queue.merchant_orders_dlq.url
    order_inbox         = aws_sqs_queue.order_inbox.url
    order_inbox_dlq     = aws_sqs_queue.order_inbox_dlq.url
    order_events        = aws_sqs_queue.order_events.url
  }
}

output "queue_arns" {
  value = {
    merchant_orders     = aws_sqs_queue.merchant_orders.arn
    merchant_orders_dlq = aws_sqs_queue.merchant_orders_dlq.arn
    order_inbox         = aws_sqs_queue.order_inbox.arn
    order_inbox_dlq     = aws_sqs_queue.order_inbox_dlq.arn
  }
}

output "transmission_table" {
  value = aws_dynamodb_table.transmissions.name
}

output "db_instance_id" {
  value = aws_db_instance.orders.identifier
}

output "db_multi_az" {
  value = aws_db_instance.orders.multi_az
}

output "migration_result" {
  value = jsondecode(aws_lambda_invocation.migrate.result)
}

output "dashboard_url" {
  value = "https://${var.region}.console.aws.amazon.com/cloudwatch/home?region=${var.region}#dashboards/dashboard/${aws_cloudwatch_dashboard.slice.dashboard_name}"
}
