# Two-AZ slice of the Delivery 3 regional cell: private application and data subnets only.
# No Internet Gateway or NAT is needed — the in-VPC functions reach SQS through an
# interface endpoint, and API Gateway / the SQS pollers are AWS-managed.

data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, 2)
}

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = "${var.project}-vpc" }
}

resource "aws_subnet" "app" {
  count             = 2
  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, 11 + count.index) # 10.10.11.0/24, 10.10.12.0/24
  availability_zone = local.azs[count.index]
  tags              = { Name = "${var.project}-app-${local.azs[count.index]}", Tier = "app" }
}

resource "aws_subnet" "data" {
  count             = 2
  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, 21 + count.index) # 10.10.21.0/24, 10.10.22.0/24
  availability_zone = local.azs[count.index]
  tags              = { Name = "${var.project}-data-${local.azs[count.index]}", Tier = "data" }
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "${var.project}-private" }
}

resource "aws_route_table_association" "app" {
  count          = 2
  subnet_id      = aws_subnet.app[count.index].id
  route_table_id = aws_route_table.private.id
}

resource "aws_route_table_association" "data" {
  count          = 2
  subnet_id      = aws_subnet.data[count.index].id
  route_table_id = aws_route_table.private.id
}

# ---------------------------------------------------------------- security groups (D3 §4.3)
resource "aws_security_group" "lambda" {
  name        = "${var.project}-app"
  description = "S-06 functions: egress only inside the VPC (RDS + SQS endpoint)"
  vpc_id      = aws_vpc.main.id

  egress {
    description = "VPC-internal traffic only"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.vpc_cidr]
  }
  tags = { Name = "${var.project}-app" }
}

resource "aws_security_group" "db" {
  name        = "${var.project}-data"
  description = "PostgreSQL reachable only from the application security group"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "PostgreSQL from S-06"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.lambda.id]
  }
  tags = { Name = "${var.project}-data" }
}

resource "aws_security_group" "endpoints" {
  name        = "${var.project}-endpoints"
  description = "HTTPS to interface endpoints from the application security group"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "HTTPS from S-06"
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    security_groups = [aws_security_group.lambda.id]
  }
  tags = { Name = "${var.project}-endpoints" }
}

resource "aws_vpc_endpoint" "sqs" {
  vpc_id              = aws_vpc.main.id
  service_name        = "com.amazonaws.${var.region}.sqs"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = aws_subnet.app[*].id
  security_group_ids  = [aws_security_group.endpoints.id]
  private_dns_enabled = true
  tags                = { Name = "${var.project}-sqs-endpoint" }
}
