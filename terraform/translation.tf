# =============================================================================
# Pattern: Translation at Scale (v1 & v2)
# Migrated from: translation/v1/template.yaml & translation/v2/template.yaml
#
# v1: S3 (batching .txt) → Lambda (batch) → S3 (translation) → Lambda (Translate API)
# v2: S3 (batching .txt) → Lambda → S3 → Lambda → SQS → Lambda (Translate)
#     → DynamoDB + S3 (results)
#
# Compliance: AES-256 on all buckets, Singapore region lock, least-privilege IAM.
# =============================================================================

# =========================
# Translation v1
# =========================

module "translation_v1_batching_bucket" {
  source      = "./modules/s3-notification-lambda"
  bucket_name = "${var.project_prefix}-${var.environment}-translate-v1-batch"
  lambda_notifications = [
    {
      lambda_arn    = aws_lambda_function.translate_v1_batching.arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".txt"
    }
  ]
  tags = { Pattern = "translation-v1" }

  depends_on = [aws_lambda_permission.translate_v1_batching_s3]
}

module "translation_v1_bucket" {
  source      = "./modules/s3-notification-lambda"
  bucket_name = "${var.project_prefix}-${var.environment}-translate-v1"
  lambda_notifications = [
    {
      lambda_arn    = aws_lambda_function.translate_v1_translator.arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".txt"
    }
  ]
  tags = { Pattern = "translation-v1" }

  depends_on = [aws_lambda_permission.translate_v1_translator_s3]
}

module "translate_v1_batching_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-translate-v1-batch-role"
  custom_policy_json = data.aws_iam_policy_document.translate_v1_batching_policy.json
  tags               = { Pattern = "translation-v1" }
}

module "translate_v1_translator_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-translate-v1-role"
  custom_policy_json = data.aws_iam_policy_document.translate_v1_translator_policy.json
  tags               = { Pattern = "translation-v1" }
}

data "aws_iam_policy_document" "translate_v1_batching_policy" {
  statement {
    sid    = "S3ReadBatching"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:ListBucket",
    ]
    resources = [
      module.translation_v1_batching_bucket.bucket_arn,
      "${module.translation_v1_batching_bucket.bucket_arn}/*",
    ]
  }
  statement {
    sid    = "S3WriteTranslation"
    effect = "Allow"
    actions = [
      "s3:PutObject",
      "s3:GetObject",
      "s3:DeleteObject",
    ]
    resources = [
      module.translation_v1_bucket.bucket_arn,
      "${module.translation_v1_bucket.bucket_arn}/*",
    ]
  }
}

data "aws_iam_policy_document" "translate_v1_translator_policy" {
  statement {
    sid    = "S3CrudTranslation"
    effect = "Allow"
    actions = [
      "s3:PutObject",
      "s3:GetObject",
      "s3:DeleteObject",
    ]
    resources = [
      module.translation_v1_bucket.bucket_arn,
      "${module.translation_v1_bucket.bucket_arn}/*",
    ]
  }
  statement {
    sid    = "TranslateAccess"
    effect = "Allow"
    actions = [
      "translate:TranslateText",
    ]
    resources = ["*"]
  }
  statement {
    sid    = "ComprehendAccess"
    effect = "Allow"
    actions = [
      "comprehend:DetectDominantLanguage",
    ]
    resources = ["*"]
  }
  statement {
    sid    = "CloudWatchMetrics"
    effect = "Allow"
    actions = [
      "cloudwatch:GetMetricStatistics",
      "cloudwatch:ListMetrics",
    ]
    resources = ["*"]
  }
}

resource "aws_lambda_function" "translate_v1_batching" {
  function_name = "${var.project_prefix}-${var.environment}-translate-v1-batching"
  role          = module.translate_v1_batching_role.role_arn
  handler       = "app.handler"
  runtime       = var.lambda_runtime
  timeout       = 15
  memory_size   = 512

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  environment {
    variables = {
      OutputBucket = module.translation_v1_bucket.bucket_name
    }
  }

  tags = {
    Pattern    = "translation-v1"
    SourcePath = "translation/v1/batchingFunction"
  }
}

resource "aws_lambda_function" "translate_v1_translator" {
  function_name = "${var.project_prefix}-${var.environment}-translate-v1-translator"
  role          = module.translate_v1_translator_role.role_arn
  handler       = "app.handler"
  runtime       = var.lambda_runtime
  timeout       = 15
  memory_size   = 128

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  environment {
    variables = {
      targetLanguage = var.translation_target_language
    }
  }

  tags = {
    Pattern    = "translation-v1"
    SourcePath = "translation/v1/translatorFunction"
  }
}

resource "aws_lambda_permission" "translate_v1_batching_s3" {
  statement_id  = "AllowS3Invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.translate_v1_batching.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = "arn:aws:s3:::${var.project_prefix}-${var.environment}-translate-v1-batch"
}

resource "aws_lambda_permission" "translate_v1_translator_s3" {
  statement_id  = "AllowS3Invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.translate_v1_translator.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = "arn:aws:s3:::${var.project_prefix}-${var.environment}-translate-v1"
}

# =========================
# Translation v2
# =========================

module "translation_v2_batching_bucket" {
  source      = "./modules/s3-notification-lambda"
  bucket_name = "${var.project_prefix}-${var.environment}-translate-v2-batch"
  lambda_notifications = [
    {
      lambda_arn    = aws_lambda_function.translate_v2_batching.arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".txt"
    }
  ]
  tags = { Pattern = "translation-v2" }

  depends_on = [aws_lambda_permission.translate_v2_batching_s3]
}

module "translation_v2_bucket" {
  source      = "./modules/s3-notification-lambda"
  bucket_name = "${var.project_prefix}-${var.environment}-translate-v2"
  lambda_notifications = [
    {
      lambda_arn    = aws_lambda_function.translate_v2_add_to_queue.arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".txt"
    }
  ]
  tags = { Pattern = "translation-v2" }

  depends_on = [aws_lambda_permission.translate_v2_add_to_queue_s3]
}

module "translation_v2_results_bucket" {
  source      = "./modules/s3-notification-lambda"
  bucket_name = "${var.project_prefix}-${var.environment}-translate-v2-results"
  tags        = { Pattern = "translation-v2" }
}

module "translation_v2_queue" {
  source              = "./modules/sqs-lambda"
  queue_name          = "${var.project_prefix}-${var.environment}-translate-v2-queue"
  consumer_lambda_arn = aws_lambda_function.translate_v2_translator.arn
  batch_size          = 1
  tags                = { Pattern = "translation-v2" }
}

module "translation_v2_table" {
  source         = "./modules/dynamodb"
  table_name     = "${var.project_prefix}-${var.environment}-translate-v2"
  hash_key       = "ID"
  range_key      = "Language"
  range_key_type = "S"
  tags           = { Pattern = "translation-v2" }
}

# --- IAM Roles ---
module "translate_v2_batching_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-translate-v2-batch-role"
  custom_policy_json = data.aws_iam_policy_document.translate_v2_batching_policy.json
  tags               = { Pattern = "translation-v2" }
}

module "translate_v2_add_to_queue_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-translate-v2-queue-role"
  custom_policy_json = data.aws_iam_policy_document.translate_v2_add_to_queue_policy.json
  tags               = { Pattern = "translation-v2" }
}

module "translate_v2_translator_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-translate-v2-role"
  custom_policy_json = data.aws_iam_policy_document.translate_v2_translator_policy.json
  tags               = { Pattern = "translation-v2" }
}

data "aws_iam_policy_document" "translate_v2_batching_policy" {
  statement {
    sid    = "S3ReadBatching"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:ListBucket",
    ]
    resources = [
      module.translation_v2_batching_bucket.bucket_arn,
      "${module.translation_v2_batching_bucket.bucket_arn}/*",
    ]
  }
  statement {
    sid    = "S3WriteTranslation"
    effect = "Allow"
    actions = [
      "s3:PutObject",
      "s3:GetObject",
      "s3:DeleteObject",
    ]
    resources = [
      module.translation_v2_bucket.bucket_arn,
      "${module.translation_v2_bucket.bucket_arn}/*",
    ]
  }
}

data "aws_iam_policy_document" "translate_v2_add_to_queue_policy" {
  statement {
    sid       = "SQSSend"
    effect    = "Allow"
    actions   = ["sqs:SendMessage"]
    resources = [module.translation_v2_queue.queue_arn]
  }
  statement {
    sid    = "S3Read"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:ListBucket",
    ]
    resources = [
      module.translation_v2_bucket.bucket_arn,
      "${module.translation_v2_bucket.bucket_arn}/*",
    ]
  }
  statement {
    sid    = "DynamoDBAccess"
    effect = "Allow"
    actions = [
      "dynamodb:PutItem",
      "dynamodb:GetItem",
      "dynamodb:UpdateItem",
      "dynamodb:DeleteItem",
    ]
    resources = [module.translation_v2_table.table_arn]
  }
}

data "aws_iam_policy_document" "translate_v2_translator_policy" {
  statement {
    sid    = "DynamoDBAccess"
    effect = "Allow"
    actions = [
      "dynamodb:PutItem",
      "dynamodb:GetItem",
      "dynamodb:UpdateItem",
      "dynamodb:DeleteItem",
    ]
    resources = [module.translation_v2_table.table_arn]
  }
  statement {
    sid    = "S3ReadTranslation"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:ListBucket",
    ]
    resources = [
      module.translation_v2_bucket.bucket_arn,
      "${module.translation_v2_bucket.bucket_arn}/*",
    ]
  }
  statement {
    sid    = "S3WriteResults"
    effect = "Allow"
    actions = [
      "s3:PutObject",
      "s3:GetObject",
      "s3:DeleteObject",
    ]
    resources = [
      module.translation_v2_results_bucket.bucket_arn,
      "${module.translation_v2_results_bucket.bucket_arn}/*",
    ]
  }
  statement {
    sid    = "TranslateAccess"
    effect = "Allow"
    actions = [
      "translate:TranslateText",
    ]
    resources = ["*"]
  }
  statement {
    sid    = "ComprehendAccess"
    effect = "Allow"
    actions = [
      "comprehend:DetectDominantLanguage",
    ]
    resources = ["*"]
  }
  statement {
    sid    = "CloudWatchMetrics"
    effect = "Allow"
    actions = [
      "cloudwatch:GetMetricStatistics",
      "cloudwatch:ListMetrics",
    ]
    resources = ["*"]
  }
  statement {
    sid    = "SQSConsume"
    effect = "Allow"
    actions = [
      "sqs:ReceiveMessage",
      "sqs:DeleteMessage",
      "sqs:GetQueueAttributes",
    ]
    resources = [module.translation_v2_queue.queue_arn]
  }
}

# --- Lambda Functions ---
resource "aws_lambda_function" "translate_v2_batching" {
  function_name = "${var.project_prefix}-${var.environment}-translate-v2-batching"
  role          = module.translate_v2_batching_role.role_arn
  handler       = "app.handler"
  runtime       = var.lambda_runtime
  timeout       = 15
  memory_size   = 512

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  environment {
    variables = {
      OutputBucket = module.translation_v2_bucket.bucket_name
    }
  }

  tags = {
    Pattern    = "translation-v2"
    SourcePath = "translation/v2/batchingFunction"
  }
}

resource "aws_lambda_function" "translate_v2_add_to_queue" {
  function_name = "${var.project_prefix}-${var.environment}-translate-v2-add-queue"
  role          = module.translate_v2_add_to_queue_role.role_arn
  handler       = "app.handler"
  runtime       = var.lambda_runtime
  timeout       = 15
  memory_size   = 128

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  environment {
    variables = {
      SQSqueueName                        = module.translation_v2_queue.queue_url
      targetLanguage                      = var.translation_target_language
      DDBtable                            = module.translation_v2_table.table_name
      AWS_NODEJS_CONNECTION_REUSE_ENABLED = "1"
    }
  }

  tags = {
    Pattern    = "translation-v2"
    SourcePath = "translation/v2/addToQueueFunction"
  }
}

resource "aws_lambda_function" "translate_v2_translator" {
  function_name                  = "${var.project_prefix}-${var.environment}-translate-v2-translator"
  role                           = module.translate_v2_translator_role.role_arn
  handler                        = "app.handler"
  runtime                        = var.lambda_runtime
  timeout                        = 10
  memory_size                    = 128
  reserved_concurrent_executions = 1

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  environment {
    variables = {
      DDBtable                            = module.translation_v2_table.table_name
      AWS_NODEJS_CONNECTION_REUSE_ENABLED = "1"
      OutputBucket                        = module.translation_v2_results_bucket.bucket_name
    }
  }

  tags = {
    Pattern    = "translation-v2"
    SourcePath = "translation/v2/translatorFunction"
  }
}

# --- Lambda Permissions ---
resource "aws_lambda_permission" "translate_v2_batching_s3" {
  statement_id  = "AllowS3Invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.translate_v2_batching.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = "arn:aws:s3:::${var.project_prefix}-${var.environment}-translate-v2-batch"
}

resource "aws_lambda_permission" "translate_v2_add_to_queue_s3" {
  statement_id  = "AllowS3Invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.translate_v2_add_to_queue.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = "arn:aws:s3:::${var.project_prefix}-${var.environment}-translate-v2"
}
