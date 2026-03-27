# =============================================================================
# Pattern: EventBridge S3 Integration (1-4)
# Migrated from: eventbridge/1-integration, 2-existing-bucket,
#                3-multi-bucket, 4-multi-multi template.yaml files
#
# CloudTrail captures S3 data events → EventBridge routes to Lambda consumers.
# Compliance: AES-256 on all buckets, Singapore region lock.
# =============================================================================

# =========================
# Pattern 1: Simple S3 → EventBridge → Lambda
# =========================

module "eb1_source_bucket" {
  source      = "./modules/s3-notification-lambda"
  bucket_name = "${var.project_prefix}-${var.environment}-eb-source"
  tags        = { Pattern = "eventbridge-1-integration" }
}

module "eb1_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-eb1-consumer-role"
  custom_policy_json = ""
  tags               = { Pattern = "eventbridge-1-integration" }
}

resource "aws_lambda_function" "eb1_consumer" {
  function_name = "${var.project_prefix}-${var.environment}-eb1-consumer"
  role          = module.eb1_role.role_arn
  handler       = "app.handler"
  runtime       = var.lambda_runtime
  timeout       = 3
  memory_size   = 128

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  tags = {
    Pattern    = "eventbridge-1-integration"
    SourcePath = "eventbridge/1-integration/eventConsumer"
  }
}

module "eb1_integration" {
  source                 = "./modules/eventbridge-s3"
  logging_bucket_name    = "${var.project_prefix}-${var.environment}-eb1-ct-logs"
  trail_name             = "${var.project_prefix}-${var.environment}-eb1-trail"
  rule_name              = "${var.project_prefix}-${var.environment}-eb1-rule"
  monitored_bucket_arns  = ["${module.eb1_source_bucket.bucket_arn}/"]
  monitored_bucket_names = [module.eb1_source_bucket.bucket_name]
  target_lambda_arns     = [aws_lambda_function.eb1_consumer.arn]
  tags                   = { Pattern = "eventbridge-1-integration" }
}

# =========================
# Pattern 3: Multi-Bucket → EventBridge → Lambda
# =========================

module "eb3_bucket_1" {
  source      = "./modules/s3-notification-lambda"
  bucket_name = "${var.project_prefix}-${var.environment}-eb-multi-1"
  tags        = { Pattern = "eventbridge-3-multi-bucket" }
}

module "eb3_bucket_2" {
  source      = "./modules/s3-notification-lambda"
  bucket_name = "${var.project_prefix}-${var.environment}-eb-multi-2"
  tags        = { Pattern = "eventbridge-3-multi-bucket" }
}

module "eb3_bucket_3" {
  source      = "./modules/s3-notification-lambda"
  bucket_name = "${var.project_prefix}-${var.environment}-eb-multi-3"
  tags        = { Pattern = "eventbridge-3-multi-bucket" }
}

module "eb3_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-eb3-consumer-role"
  custom_policy_json = ""
  tags               = { Pattern = "eventbridge-3-multi-bucket" }
}

resource "aws_lambda_function" "eb3_consumer" {
  function_name = "${var.project_prefix}-${var.environment}-eb3-consumer"
  role          = module.eb3_role.role_arn
  handler       = "app.handler"
  runtime       = var.lambda_runtime
  timeout       = 3
  memory_size   = 128

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  tags = {
    Pattern    = "eventbridge-3-multi-bucket"
    SourcePath = "eventbridge/3-multi-bucket/eventConsumer"
  }
}

module "eb3_integration" {
  source              = "./modules/eventbridge-s3"
  logging_bucket_name = "${var.project_prefix}-${var.environment}-eb3-ct-logs"
  trail_name          = "${var.project_prefix}-${var.environment}-eb3-trail"
  rule_name           = "${var.project_prefix}-${var.environment}-eb3-rule"
  monitored_bucket_arns = [
    "${module.eb3_bucket_1.bucket_arn}/",
    "${module.eb3_bucket_2.bucket_arn}/",
    "${module.eb3_bucket_3.bucket_arn}/",
  ]
  monitored_bucket_names = [
    module.eb3_bucket_1.bucket_name,
    module.eb3_bucket_2.bucket_name,
    module.eb3_bucket_3.bucket_name,
  ]
  target_lambda_arns = [aws_lambda_function.eb3_consumer.arn]
  tags               = { Pattern = "eventbridge-3-multi-bucket" }
}

# =========================
# Pattern 4: Multi-Bucket → EventBridge → Multi-Lambda (N:M)
# =========================

module "eb4_bucket_1" {
  source      = "./modules/s3-notification-lambda"
  bucket_name = "${var.project_prefix}-${var.environment}-eb-nm-1"
  tags        = { Pattern = "eventbridge-4-multi-multi" }
}

module "eb4_bucket_2" {
  source      = "./modules/s3-notification-lambda"
  bucket_name = "${var.project_prefix}-${var.environment}-eb-nm-2"
  tags        = { Pattern = "eventbridge-4-multi-multi" }
}

module "eb4_bucket_3" {
  source      = "./modules/s3-notification-lambda"
  bucket_name = "${var.project_prefix}-${var.environment}-eb-nm-3"
  tags        = { Pattern = "eventbridge-4-multi-multi" }
}

module "eb4_role_1" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-eb4-consumer1-role"
  custom_policy_json = ""
  tags               = { Pattern = "eventbridge-4-multi-multi" }
}

module "eb4_role_2" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-eb4-consumer2-role"
  custom_policy_json = ""
  tags               = { Pattern = "eventbridge-4-multi-multi" }
}

module "eb4_role_3" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-eb4-consumer3-role"
  custom_policy_json = ""
  tags               = { Pattern = "eventbridge-4-multi-multi" }
}

resource "aws_lambda_function" "eb4_consumer_1" {
  function_name = "${var.project_prefix}-${var.environment}-eb4-consumer-1"
  role          = module.eb4_role_1.role_arn
  handler       = "app.handler"
  runtime       = var.lambda_runtime
  timeout       = 3
  memory_size   = 128

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  tags = {
    Pattern    = "eventbridge-4-multi-multi"
    SourcePath = "eventbridge/4-multi-multi/eventConsumer1"
  }
}

resource "aws_lambda_function" "eb4_consumer_2" {
  function_name = "${var.project_prefix}-${var.environment}-eb4-consumer-2"
  role          = module.eb4_role_2.role_arn
  handler       = "app.handler"
  runtime       = var.lambda_runtime
  timeout       = 3
  memory_size   = 128

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  tags = {
    Pattern    = "eventbridge-4-multi-multi"
    SourcePath = "eventbridge/4-multi-multi/eventConsumer2"
  }
}

resource "aws_lambda_function" "eb4_consumer_3" {
  function_name = "${var.project_prefix}-${var.environment}-eb4-consumer-3"
  role          = module.eb4_role_3.role_arn
  handler       = "app.handler"
  runtime       = var.lambda_runtime
  timeout       = 3
  memory_size   = 128

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  tags = {
    Pattern    = "eventbridge-4-multi-multi"
    SourcePath = "eventbridge/4-multi-multi/eventConsumer3"
  }
}

module "eb4_integration" {
  source              = "./modules/eventbridge-s3"
  logging_bucket_name = "${var.project_prefix}-${var.environment}-eb4-ct-logs"
  trail_name          = "${var.project_prefix}-${var.environment}-eb4-trail"
  rule_name           = "${var.project_prefix}-${var.environment}-eb4-rule"
  monitored_bucket_arns = [
    "${module.eb4_bucket_1.bucket_arn}/",
    "${module.eb4_bucket_2.bucket_arn}/",
    "${module.eb4_bucket_3.bucket_arn}/",
  ]
  monitored_bucket_names = [
    module.eb4_bucket_1.bucket_name,
    module.eb4_bucket_2.bucket_name,
    module.eb4_bucket_3.bucket_name,
  ]
  target_lambda_arns = [
    aws_lambda_function.eb4_consumer_1.arn,
    aws_lambda_function.eb4_consumer_2.arn,
    aws_lambda_function.eb4_consumer_3.arn,
  ]
  tags = { Pattern = "eventbridge-4-multi-multi" }
}
