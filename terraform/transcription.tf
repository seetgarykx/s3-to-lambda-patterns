# =============================================================================
# Pattern: Audio Transcription & Sentiment Analysis
# Migrated from: transcription/template.yaml
#
# Flow: S3 (.mp3) → Lambda (Transcribe) → S3 (.json)
#       S3 (.json) → Lambda (Comprehend sentiment) → DynamoDB
#
# Compliance: AES-256 on all buckets, Singapore region lock, least-privilege IAM.
# =============================================================================

module "transcription_bucket" {
  source      = "./modules/s3-notification-lambda"
  bucket_name = "${var.project_prefix}-${var.environment}-transcription"
  lambda_notifications = [
    {
      lambda_arn    = aws_lambda_function.transcribe.arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".mp3"
    },
    {
      lambda_arn    = aws_lambda_function.sentiment.arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".json"
    },
  ]
  tags = { Pattern = "transcription" }

  depends_on = [
    aws_lambda_permission.transcribe_s3,
    aws_lambda_permission.sentiment_s3,
  ]
}

module "transcription_results_table" {
  source     = "./modules/dynamodb"
  table_name = "${var.project_prefix}-${var.environment}-transcription-results"
  hash_key   = "partitionKey"
  tags       = { Pattern = "transcription" }
}

# --- IAM Roles ---
module "transcribe_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-transcribe-role"
  custom_policy_json = data.aws_iam_policy_document.transcribe_policy.json
  tags               = { Pattern = "transcription" }
}

module "sentiment_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-sentiment-role"
  custom_policy_json = data.aws_iam_policy_document.sentiment_policy.json
  tags               = { Pattern = "transcription" }
}

data "aws_iam_policy_document" "transcribe_policy" {
  statement {
    sid    = "S3Access"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:ListBucket",
    ]
    resources = [
      module.transcription_bucket.bucket_arn,
      "${module.transcription_bucket.bucket_arn}/*",
    ]
  }
  statement {
    sid    = "TranscribeAccess"
    effect = "Allow"
    actions = [
      "transcribe:StartTranscriptionJob",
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

data "aws_iam_policy_document" "sentiment_policy" {
  statement {
    sid    = "DynamoDBAccess"
    effect = "Allow"
    actions = [
      "dynamodb:PutItem",
      "dynamodb:GetItem",
      "dynamodb:UpdateItem",
      "dynamodb:DeleteItem",
    ]
    resources = [module.transcription_results_table.table_arn]
  }
  statement {
    sid    = "S3ReadAccess"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:ListBucket",
    ]
    resources = [
      module.transcription_bucket.bucket_arn,
      "${module.transcription_bucket.bucket_arn}/*",
    ]
  }
  statement {
    sid    = "ComprehendAccess"
    effect = "Allow"
    actions = [
      "comprehend:DetectSentiment",
    ]
    resources = ["*"]
  }
}

# --- Lambda Functions ---
resource "aws_lambda_function" "transcribe" {
  function_name = "${var.project_prefix}-${var.environment}-transcribe"
  role          = module.transcribe_role.role_arn
  handler       = "app.handler"
  runtime       = var.lambda_runtime
  timeout       = 10
  memory_size   = 128

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  tags = {
    Pattern    = "transcription"
    SourcePath = "transcription/transcribeFunction"
  }
}

resource "aws_lambda_function" "sentiment" {
  function_name = "${var.project_prefix}-${var.environment}-sentiment"
  role          = module.sentiment_role.role_arn
  handler       = "app.handler"
  runtime       = var.lambda_runtime
  timeout       = 10
  memory_size   = 128

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  environment {
    variables = {
      DDBtable = module.transcription_results_table.table_name
    }
  }

  tags = {
    Pattern    = "transcription"
    SourcePath = "transcription/sentimentFunction"
  }
}

# --- Lambda Permissions ---
resource "aws_lambda_permission" "transcribe_s3" {
  statement_id  = "AllowS3InvokeTranscribe"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.transcribe.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = "arn:aws:s3:::${var.project_prefix}-${var.environment}-transcription"
}

resource "aws_lambda_permission" "sentiment_s3" {
  statement_id  = "AllowS3InvokeSentiment"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.sentiment.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = "arn:aws:s3:::${var.project_prefix}-${var.environment}-transcription"
}
