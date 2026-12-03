terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.80"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.6"
    }
  }
}

locals {
  # Non-empty only when the slice runs on a local AWS emulator such as Floci (see ../floci/README.md).
  emulated = var.aws_endpoint != ""
}

provider "aws" {
  region = var.region

  # Real AWS (AWS Academy): every value below is null/false and the provider behaves as usual.
  # Emulator: fixed test credentials, no account/metadata look-ups, every service on one endpoint.
  access_key                  = local.emulated ? "test" : null
  secret_key                  = local.emulated ? "test" : null
  skip_credentials_validation = local.emulated
  skip_requesting_account_id  = local.emulated
  skip_metadata_api_check     = local.emulated
  s3_use_path_style           = local.emulated

  dynamic "endpoints" {
    for_each = local.emulated ? [var.aws_endpoint] : []
    content {
      apigatewayv2     = endpoints.value
      cloudwatch       = endpoints.value
      cloudwatchevents = endpoints.value
      cloudwatchlogs   = endpoints.value
      dynamodb         = endpoints.value
      ec2              = endpoints.value
      iam              = endpoints.value
      lambda           = endpoints.value
      rds              = endpoints.value
      sns              = endpoints.value
      sqs              = endpoints.value
      sts              = endpoints.value
    }
  }

  default_tags {
    tags = {
      Project   = "doordash-cloud"
      Team      = "group2"
      Delivery  = "4"
      Slice     = "place-order"
      ManagedBy = "terraform"
    }
  }
}
