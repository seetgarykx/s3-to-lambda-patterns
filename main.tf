# =============================================================================
# Sovereign Cloud Migration — S3-to-Lambda via EventBridge
# Region: ap-southeast-1 (Singapore)
#
# This Terraform configuration provisions:
#   1. Source and destination S3 buckets with Public Access Block
#   2. An IAM role and policy for the Lambda function (Least Privilege)
#   3. A Python 3.12 Lambda function
#   4. An EventBridge rule that routes S3 PutObject events to the Lambda
#   5. CloudWatch Log Group with a defined retention policy
# =============================================================================

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.0"
    }
  }
}

# ---------------------------------------------------------------------------
# Provider — locked to the sovereign region
# ---------------------------------------------------------------------------

provider "aws" {
  region = "ap-southeast-1"

  default_tags {
    tags = {
      Project     = "s3-to-lambda-sovereign"
      Environment = "gov"
      ManagedBy   = "terraform"
      Compliance  = "sovereign-cloud"
    }
  }
}

# ---------------------------------------------------------------------------
# Data sources
# ---------------------------------------------------------------------------

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# ---------------------------------------------------------------------------
# Variables
# ---------------------------------------------------------------------------

variable "project_prefix" {
  description = "Naming prefix for all resources"
  type        = string
  default     = "gov-s3-lambda"
}

variable "lambda_log_retention_days" {
  description = "CloudWatch Logs retention in days"
  type        = number
  default     = 90
}

variable "lambda_timeout" {
  description = "Lambda function timeout in seconds"
  type        = number
  default     = 60
}

variable "lambda_memory_size" {
  description = "Lambda function memory in MB"
  type        = number
  default     = 256
}

# ---------------------------------------------------------------------------
# S3 Buckets — Source & Destination
# ---------------------------------------------------------------------------

resource "aws_s3_bucket" "source" {
  bucket        = "${var.project_prefix}-source-${data.aws_caller_identity.current.account_id}"
  force_destroy = false

  tags = {
    Name = "${var.project_prefix}-source"
    Role = "event-source"
  }
}

resource "aws_s3_bucket" "destination" {
  bucket        = "${var.project_prefix}-dest-${data.aws_caller_identity.current.account_id}"
  force_destroy = false

  tags = {
    Name = "${var.project_prefix}-destination"
    Role = "event-destination"
  }
}

# --- Versioning ---------------------------------------------------------

resource "aws_s3_bucket_versioning" "source" {
  bucket = aws_s3_bucket.source.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_versioning" "destination" {
  bucket = aws_s3_bucket.destination.id
  versioning_configuration {
    status = "Enabled"
  }
}

# --- Server-Side Encryption (SSE-S3) ------------------------------------

resource "aws_s3_bucket_server_side_encryption_configuration" "source" {
  bucket = aws_s3_bucket.source.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "aws:kms"
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "destination" {
  bucket = aws_s3_bucket.destination.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "aws:kms"
    }
    bucket_key_enabled = true
  }
}

# --- Public Access Block (MANDATORY for sovereign / gov workloads) ------

resource "aws_s3_bucket_public_access_block" "source" {
  bucket = aws_s3_bucket.source.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_public_access_block" "destination" {
  bucket = aws_s3_bucket.destination.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# --- Enable EventBridge notifications on the source bucket ---------------

resource "aws_s3_bucket_notification" "source_eventbridge" {
  bucket      = aws_s3_bucket.source.id
  eventbridge = true
}

# ---------------------------------------------------------------------------
# IAM Role & Policy — Least Privilege for the Lambda function
# ---------------------------------------------------------------------------

data "aws_iam_policy_document" "lambda_assume_role" {
  statement {
    sid     = "LambdaAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda_exec" {
  name               = "${var.project_prefix}-lambda-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json

  tags = {
    Name = "${var.project_prefix}-lambda-role"
  }
}

# Scoped policy: read from source, write to destination, write logs
data "aws_iam_policy_document" "lambda_permissions" {
  # Read from the source bucket
  statement {
    sid    = "S3ReadSource"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:GetObjectVersion",
    ]
    resources = [
      "${aws_s3_bucket.source.arn}/*",
    ]
  }

  # Write to the destination bucket
  statement {
    sid    = "S3WriteDestination"
    effect = "Allow"
    actions = [
      "s3:PutObject",
    ]
    resources = [
      "${aws_s3_bucket.destination.arn}/*",
    ]
  }

  # CloudWatch Logs — scoped to the function's log group
  statement {
    sid    = "CloudWatchLogs"
    effect = "Allow"
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
    ]
    resources = [
      "${aws_cloudwatch_log_group.lambda.arn}:*",
    ]
  }

  # KMS permissions for SSE-KMS encrypted objects
  statement {
    sid    = "KMSDecryptEncrypt"
    effect = "Allow"
    actions = [
      "kms:Decrypt",
      "kms:GenerateDataKey",
    ]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values = [
        "s3.${data.aws_region.current.name}.amazonaws.com",
      ]
    }
  }
}

resource "aws_iam_role_policy" "lambda_permissions" {
  name   = "${var.project_prefix}-lambda-policy"
  role   = aws_iam_role.lambda_exec.id
  policy = data.aws_iam_policy_document.lambda_permissions.json
}

# ---------------------------------------------------------------------------
# CloudWatch Log Group
# ---------------------------------------------------------------------------

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${var.project_prefix}-event-consumer"
  retention_in_days = var.lambda_log_retention_days

  tags = {
    Name = "${var.project_prefix}-logs"
  }
}

# ---------------------------------------------------------------------------
# Lambda Function
# ---------------------------------------------------------------------------

data "archive_file" "lambda_zip" {
  type        = "zip"
  source_dir  = "${path.module}/lambda"
  output_path = "${path.module}/.build/lambda.zip"
}

resource "aws_lambda_function" "event_consumer" {
  function_name    = "${var.project_prefix}-event-consumer"
  description      = "Processes S3 PutObject events via EventBridge (Sovereign Cloud)"
  role             = aws_iam_role.lambda_exec.arn
  handler          = "handler.handler"
  runtime          = "python3.12"
  timeout          = var.lambda_timeout
  memory_size      = var.lambda_memory_size
  filename         = data.archive_file.lambda_zip.output_path
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256

  environment {
    variables = {
      LOG_LEVEL            = "INFO"
      AWS_SOVEREIGN_REGION = "ap-southeast-1"
      DESTINATION_BUCKET   = aws_s3_bucket.destination.id
    }
  }

  tracing_config {
    mode = "Active"
  }

  reserved_concurrent_executions = 10

  depends_on = [
    aws_iam_role_policy.lambda_permissions,
    aws_cloudwatch_log_group.lambda,
  ]

  tags = {
    Name = "${var.project_prefix}-event-consumer"
  }
}

# ---------------------------------------------------------------------------
# EventBridge Rule — S3 PutObject on the source bucket
# ---------------------------------------------------------------------------

resource "aws_cloudwatch_event_rule" "s3_put_object" {
  name        = "${var.project_prefix}-s3-put-rule"
  description = "Captures PutObject events from the source S3 bucket"

  event_pattern = jsonencode({
    source      = ["aws.s3"]
    detail-type = ["Object Created"]
    detail = {
      bucket = {
        name = [aws_s3_bucket.source.id]
      }
    }
  })

  tags = {
    Name = "${var.project_prefix}-s3-put-rule"
  }
}

resource "aws_cloudwatch_event_target" "lambda_target" {
  rule      = aws_cloudwatch_event_rule.s3_put_object.name
  target_id = "${var.project_prefix}-lambda-target"
  arn       = aws_lambda_function.event_consumer.arn
}

resource "aws_lambda_permission" "allow_eventbridge" {
  statement_id  = "AllowEventBridgeInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.event_consumer.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.s3_put_object.arn
}

# ---------------------------------------------------------------------------
# Outputs
# ---------------------------------------------------------------------------

output "source_bucket_name" {
  description = "Name of the S3 source bucket"
  value       = aws_s3_bucket.source.id
}

output "destination_bucket_name" {
  description = "Name of the S3 destination bucket"
  value       = aws_s3_bucket.destination.id
}

output "lambda_function_name" {
  description = "Name of the Lambda function"
  value       = aws_lambda_function.event_consumer.function_name
}

output "lambda_function_arn" {
  description = "ARN of the Lambda function"
  value       = aws_lambda_function.event_consumer.arn
}

output "eventbridge_rule_arn" {
  description = "ARN of the EventBridge rule"
  value       = aws_cloudwatch_event_rule.s3_put_object.arn
}

output "aws_region" {
  description = "AWS region (sovereign)"
  value       = data.aws_region.current.name
}
