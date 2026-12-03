variable "region" {
  description = "AWS Academy Learner Lab supports us-east-1 and us-west-2."
  type        = string
  default     = "us-east-1"
}

variable "project" {
  description = "Name prefix for every resource."
  type        = string
  default     = "dd-proto"
}

variable "lab_role_name" {
  description = "Learner Lab accounts cannot create IAM roles; every function uses the pre-created LabRole."
  type        = string
  default     = "LabRole"
}

variable "build_dir" {
  description = "Directory with the Lambda packages produced by setup.sh."
  type        = string
  default     = "../build"
}

variable "vpc_cidr" {
  description = "Same CIDR as the us-east-1 cell of Delivery 3 (10.10.0.0/16)."
  type        = string
  default     = "10.10.0.0/16"
}

variable "db_instance_class" {
  description = "Learner Lab allows nano/micro/small/medium RDS classes."
  type        = string
  default     = "db.t3.micro"
}

variable "db_engine_version" {
  description = "PostgreSQL major version (RDS picks the default minor)."
  type        = string
  default     = "16"
}

variable "db_multi_az" {
  description = "Set to true if your Learner Lab allows Multi-AZ RDS; Scenario C then performs a real failover."
  type        = bool
  default     = false
}

variable "db_backup_retention_days" {
  description = "Automated backups / PITR window. Set 0 if the lab rejects backups."
  type        = number
  default     = 1
}

variable "lambda_tracing_mode" {
  description = "X-Ray tracing for the functions: PassThrough or Active."
  type        = string
  default     = "PassThrough"
}

variable "enable_api_access_logs" {
  description = "API Gateway access logs to CloudWatch (disable if the lab blocks the service-linked role)."
  type        = bool
  default     = false
}

variable "log_retention_days" {
  type    = number
  default = 7
}

variable "alarm_email" {
  description = "Optional e-mail subscribed to the alarm topic (confirm the subscription e-mail)."
  type        = string
  default     = ""
}

variable "worker_max_concurrency" {
  description = "Maximum concurrent worker invocations per SQS event source (minimum 2)."
  type        = number
  default     = 5
}

variable "consumer_max_concurrency" {
  description = "Maximum concurrent S-06 inbox consumers (bounded to protect RDS connections)."
  type        = number
  default     = 2
}

variable "aws_endpoint" {
  description = "Empty for real AWS (AWS Academy). Set to the emulator URL (e.g. http://localhost:4566) to run the slice on Floci; see ../floci/README.md."
  type        = string
  default     = ""
}

variable "db_ssl" {
  description = "TLS mode of the PostgreSQL connections: require (AWS, default) or disable (Floci with the stock postgres:16-alpine image, which has TLS off)."
  type        = string
  default     = "require"
  validation {
    condition     = contains(["require", "verify", "disable"], var.db_ssl)
    error_message = "db_ssl must be require, verify or disable."
  }
}
