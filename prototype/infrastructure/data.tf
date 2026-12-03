# ------------------------------------------------------------------ S-06 Order database (RDS)
resource "random_password" "db" {
  length  = 24
  special = false
}

resource "aws_db_subnet_group" "orders" {
  name       = "${var.project}-orders"
  subnet_ids = aws_subnet.data[*].id
}

resource "aws_db_instance" "orders" {
  identifier                   = "${var.project}-orders"
  engine                       = "postgres"
  engine_version               = var.db_engine_version
  instance_class               = var.db_instance_class
  allocated_storage            = 20
  storage_type                 = "gp2"
  storage_encrypted            = true
  db_name                      = "orders"
  username                     = "order_svc"
  password                     = random_password.db.result
  port                         = 5432
  db_subnet_group_name         = aws_db_subnet_group.orders.name
  vpc_security_group_ids       = [aws_security_group.db.id]
  publicly_accessible          = false
  multi_az                     = var.db_multi_az
  backup_retention_period      = var.db_backup_retention_days
  auto_minor_version_upgrade   = true
  performance_insights_enabled = false
  monitoring_interval          = 0
  apply_immediately            = true
  deletion_protection          = false
  skip_final_snapshot          = true
  copy_tags_to_snapshot        = true
  tags                         = { Name = "${var.project}-orders", Service = "S-06" }
}

# ------------------------------------------------ S-08 Merchant Integration store (DynamoDB)
resource "aws_dynamodb_table" "transmissions" {
  name         = "${var.project}-merchant-transmissions"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "order_id"

  attribute {
    name = "order_id"
    type = "S"
  }

  ttl {
    attribute_name = "expires_at"
    enabled        = true
  }

  point_in_time_recovery {
    enabled = true
  }

  server_side_encryption {
    enabled = true
  }

  tags = { Service = "S-08" }
}

# ------------------------------------------------------------------------- queues (D3 §6.2)
resource "aws_sqs_queue" "merchant_orders_dlq" {
  name                      = "${var.project}-merchant-orders-dlq"
  message_retention_seconds = 1209600
  sqs_managed_sse_enabled   = true
}

resource "aws_sqs_queue" "merchant_orders" {
  name                       = "${var.project}-merchant-orders"
  visibility_timeout_seconds = 30 # 6 x worker timeout (5 s)
  message_retention_seconds  = 1209600
  receive_wait_time_seconds  = 20
  sqs_managed_sse_enabled    = true
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.merchant_orders_dlq.arn
    maxReceiveCount     = 5
  })
  tags = { Purpose = "Q1 order events to S-08" }
}

resource "aws_sqs_queue" "order_inbox_dlq" {
  name                      = "${var.project}-order-inbox-dlq"
  message_retention_seconds = 1209600
  sqs_managed_sse_enabled   = true
}

resource "aws_sqs_queue" "order_inbox" {
  name                       = "${var.project}-order-inbox"
  visibility_timeout_seconds = 60 # 3 x consumer timeout (20 s)
  message_retention_seconds  = 1209600
  receive_wait_time_seconds  = 20
  sqs_managed_sse_enabled    = true
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.order_inbox_dlq.arn
    maxReceiveCount     = 5
  })
  tags = { Purpose = "merchant.events to S-06" }
}

# Stand-in for the order.events topic of Delivery 3 (consumers outside the slice: notifications, payment void,
# analytics). Only OrderCreated goes to merchant_orders; terminal order events land here (finding F9).
resource "aws_sqs_queue" "order_events" {
  name                      = "${var.project}-order-events"
  message_retention_seconds = 345600 # 4 days: no consumer inside the slice
  sqs_managed_sse_enabled   = true
  tags                      = { Purpose = "order.events stand-in (OrderConfirmed/OrderCancelled)" }
}
