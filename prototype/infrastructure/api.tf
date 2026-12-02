# ------------------------------------------------- Amazon API Gateway (HTTP API) — S-01 edge
resource "aws_apigatewayv2_api" "http" {
  name          = "${var.project}-api"
  protocol_type = "HTTP"
  description   = "DoorDash Team 2 — place-order vertical slice"

  cors_configuration {
    allow_origins = ["*"]
    allow_methods = ["GET", "POST"]
    allow_headers = ["content-type", "idempotency-key"]
  }
}

resource "aws_apigatewayv2_integration" "order_api" {
  api_id                 = aws_apigatewayv2_api.http.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.order["order-api"].invoke_arn
  payload_format_version = "2.0"
  timeout_milliseconds   = 12000
}

resource "aws_apigatewayv2_route" "routes" {
  for_each  = toset(["POST /v1/orders", "GET /v1/orders/{orderId}", "GET /health"])
  api_id    = aws_apigatewayv2_api.http.id
  route_key = each.value
  target    = "integrations/${aws_apigatewayv2_integration.order_api.id}"
}

resource "aws_cloudwatch_log_group" "api_access" {
  count             = var.enable_api_access_logs ? 1 : 0
  name              = "/aws/apigateway/${var.project}-api"
  retention_in_days = var.log_retention_days
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.http.id
  name        = "$default"
  auto_deploy = true

  # Edge throttling (D3 WAF/API rate limits) sized for the Learner Lab account.
  default_route_settings {
    throttling_burst_limit   = 200
    throttling_rate_limit    = 100
    detailed_metrics_enabled = true
  }

  dynamic "access_log_settings" {
    for_each = var.enable_api_access_logs ? [1] : []
    content {
      destination_arn = aws_cloudwatch_log_group.api_access[0].arn
      format = jsonencode({
        requestId = "$context.requestId", routeKey = "$context.routeKey", status = "$context.status",
        latency = "$context.responseLatency", integrationLatency = "$context.integrationLatency",
        integrationError = "$context.integrationErrorMessage", ip = "$context.identity.sourceIp"
      })
    }
  }
}

resource "aws_lambda_permission" "api" {
  statement_id  = "AllowApiGateway"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.order["order-api"].function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.http.execution_arn}/*/*"
}
