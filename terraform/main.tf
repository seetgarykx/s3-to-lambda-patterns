###############################################################################
# Terraform – S3-to-Lambda Migration
#
# Provisions:
#   1. Source & Destination S3 buckets (public access blocked)
#   2. Lambda function (Python 3.12) with IAM least-privilege role
#   3. S3 → Lambda event notification on object creation
#
# Region: ap-southeast-1 (Singapore) – sovereignty requirement
###############################################################################

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# ---------- Provider ----------------------------------------------------------

provider "aws" {
  region = "ap-southeast-1" # Singapore – data sovereignty requirement
}

# ---------- Variables ---------------------------------------------------------

variable "project_name" {
  description = "Short project identifier used as a naming prefix."
  type        = string
  default     = "s3-lambda-patterns"
}

variable "environment" {
  description = "Deployment environment (e.g. dev, staging, prod)."
  type        = string
  default     = "prod"
}

# ---------- Locals ------------------------------------------------------------

locals {
  source_bucket_name      = "${var.project_name}-source-${var.environment}"
  destination_bucket_name = "${var.project_name}-dest-${var.environment}"
  lambda_function_name    = "${var.project_name}-processor-${var.environment}"

  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "terraform"
    Compliance  = "government-audit"
  }
}

###############################################################################
# S3 – Source Bucket
###############################################################################

resource "aws_s3_bucket" "source" {
  bucket = local.source_bucket_name
  tags   = local.common_tags
}

resource "aws_s3_bucket_versioning" "source" {
  bucket = aws_s3_bucket.source.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "source" {
  bucket = aws_s3_bucket.source.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "aws:kms"
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "source" {
  bucket = aws_s3_bucket.source.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

###############################################################################
# S3 – Destination Bucket
###############################################################################

resource "aws_s3_bucket" "destination" {
  bucket = local.destination_bucket_name
  tags   = local.common_tags
}

resource "aws_s3_bucket_versioning" "destination" {
  bucket = aws_s3_bucket.destination.id

  versioning_configuration {
    status = "Enabled"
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

resource "aws_s3_bucket_public_access_block" "destination" {
  bucket = aws_s3_bucket.destination.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

###############################################################################
# IAM – Lambda Execution Role (Least Privilege)
###############################################################################

data "aws_iam_policy_document" "lambda_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda_exec" {
  name               = "${local.lambda_function_name}-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json
  tags               = local.common_tags
}

# Policy: read from source bucket only
data "aws_iam_policy_document" "lambda_s3_read_source" {
  statement {
    sid    = "S3ReadSource"
    effect = "Allow"

    actions = [
      "s3:GetObject",
    ]

    resources = [
      "${aws_s3_bucket.source.arn}/*",
    ]
  }
}

resource "aws_iam_policy" "lambda_s3_read_source" {
  name   = "${local.lambda_function_name}-s3-read-source"
  policy = data.aws_iam_policy_document.lambda_s3_read_source.json
  tags   = local.common_tags
}

resource "aws_iam_role_policy_attachment" "lambda_s3_read_source" {
  role       = aws_iam_role.lambda_exec.name
  policy_arn = aws_iam_policy.lambda_s3_read_source.arn
}

# Policy: write to destination bucket only
data "aws_iam_policy_document" "lambda_s3_write_dest" {
  statement {
    sid    = "S3WriteDest"
    effect = "Allow"

    actions = [
      "s3:PutObject",
    ]

    resources = [
      "${aws_s3_bucket.destination.arn}/*",
    ]
  }
}

resource "aws_iam_policy" "lambda_s3_write_dest" {
  name   = "${local.lambda_function_name}-s3-write-dest"
  policy = data.aws_iam_policy_document.lambda_s3_write_dest.json
  tags   = local.common_tags
}

resource "aws_iam_role_policy_attachment" "lambda_s3_write_dest" {
  role       = aws_iam_role.lambda_exec.name
  policy_arn = aws_iam_policy.lambda_s3_write_dest.arn
}

# Policy: CloudWatch Logs (scoped to this function's log group)
data "aws_iam_policy_document" "lambda_logging" {
  statement {
    sid    = "CloudWatchLogs"
    effect = "Allow"

    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents",
    ]

    resources = [
      "arn:aws:logs:ap-southeast-1:*:log-group:/aws/lambda/${local.lambda_function_name}:*",
    ]
  }
}

resource "aws_iam_policy" "lambda_logging" {
  name   = "${local.lambda_function_name}-logging"
  policy = data.aws_iam_policy_document.lambda_logging.json
  tags   = local.common_tags
}

resource "aws_iam_role_policy_attachment" "lambda_logging" {
  role       = aws_iam_role.lambda_exec.name
  policy_arn = aws_iam_policy.lambda_logging.arn
}

###############################################################################
# CloudWatch Log Group (explicit, with retention)
###############################################################################

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${local.lambda_function_name}"
  retention_in_days = 90
  tags              = local.common_tags
}

###############################################################################
# Lambda Function
###############################################################################

data "archive_file" "lambda_zip" {
  type        = "zip"
  source_file = "${path.module}/../lambda/lambda_function.py"
  output_path = "${path.module}/lambda_function.zip"
}

resource "aws_lambda_function" "processor" {
  function_name    = local.lambda_function_name
  description      = "Processes S3 upload events – reads from source, writes to destination bucket."
  role             = aws_iam_role.lambda_exec.arn
  handler          = "lambda_function.lambda_handler"
  runtime          = "python3.12"
  timeout          = 60
  memory_size      = 256
  filename         = data.archive_file.lambda_zip.output_path
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256

  environment {
    variables = {
      DESTINATION_BUCKET = aws_s3_bucket.destination.id
    }
  }

  tags = local.common_tags

  depends_on = [
    aws_iam_role_policy_attachment.lambda_s3_read_source,
    aws_iam_role_policy_attachment.lambda_s3_write_dest,
    aws_iam_role_policy_attachment.lambda_logging,
    aws_cloudwatch_log_group.lambda,
  ]
}

###############################################################################
# S3 → Lambda Event Notification
###############################################################################

resource "aws_lambda_permission" "allow_s3" {
  statement_id  = "AllowS3Invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.processor.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = aws_s3_bucket.source.arn
}

resource "aws_s3_bucket_notification" "source_notification" {
  bucket = aws_s3_bucket.source.id

  lambda_function {
    lambda_function_arn = aws_lambda_function.processor.arn
    events              = ["s3:ObjectCreated:*"]
  }

  depends_on = [aws_lambda_permission.allow_s3]
}

###############################################################################
# Outputs
###############################################################################

output "source_bucket_name" {
  description = "Name of the source S3 bucket."
  value       = aws_s3_bucket.source.id
}

output "destination_bucket_name" {
  description = "Name of the destination S3 bucket."
  value       = aws_s3_bucket.destination.id
}

output "lambda_function_name" {
  description = "Name of the Lambda function."
  value       = aws_lambda_function.processor.function_name
}

output "lambda_function_arn" {
  description = "ARN of the Lambda function."
  value       = aws_lambda_function.processor.arn
}

output "lambda_role_arn" {
  description = "ARN of the Lambda execution role."
  value       = aws_iam_role.lambda_exec.arn
}

output "aws_region" {
  description = "AWS region where all resources are deployed."
  value       = "ap-southeast-1"
}
