# =============================================================================
# Pattern: DynamoDB Importer (v1 & v2)
# Migrated from: ddbImporter/v1/template.yaml & ddbImporter/v2/template.yaml
#
# v1: S3 (.json upload) → Lambda → DynamoDB
# v2: S3 (.json upload) → Lambda → SQS → Lambda → DynamoDB
#
# Compliance: AES-256 on all buckets, Singapore region lock, least-privilege IAM.
# =============================================================================

# =========================
# DDB Importer v1
# =========================

module "ddb_importer_v1_bucket" {
  source      = "./modules/s3-notification-lambda"
  bucket_name = "${var.project_prefix}-${var.environment}-ddb-importer-v1"
  lambda_notifications = [
    {
      lambda_arn    = aws_lambda_function.ddb_import_v1.arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".json"
    }
  ]
  tags = { Pattern = "ddb-importer-v1" }

  depends_on = [aws_lambda_permission.ddb_import_v1_s3]
}

module "ddb_importer_v1_table" {
  source     = "./modules/dynamodb"
  table_name = "${var.project_prefix}-${var.environment}-ddb-importer-v1"
  hash_key   = "ID"
  tags       = { Pattern = "ddb-importer-v1" }
}

# IAM Role for v1 Import Function
module "ddb_importer_v1_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-ddb-importer-v1-role"
  custom_policy_json = data.aws_iam_policy_document.ddb_importer_v1_policy.json
  tags               = { Pattern = "ddb-importer-v1" }
}

data "aws_iam_policy_document" "ddb_importer_v1_policy" {
  statement {
    sid    = "DynamoDBAccess"
    effect = "Allow"
    actions = [
      "dynamodb:PutItem",
      "dynamodb:GetItem",
      "dynamodb:UpdateItem",
      "dynamodb:DeleteItem",
      "dynamodb:BatchWriteItem",
    ]
    resources = [module.ddb_importer_v1_table.table_arn]
  }
  statement {
    sid    = "S3Access"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:ListBucket",
    ]
    resources = [
      module.ddb_importer_v1_bucket.bucket_arn,
      "${module.ddb_importer_v1_bucket.bucket_arn}/*",
    ]
  }
}

resource "aws_lambda_function" "ddb_import_v1" {
  function_name = "${var.project_prefix}-${var.environment}-ddb-import-v1"
  role          = module.ddb_importer_v1_role.role_arn
  handler       = "app.handler"
  runtime       = var.lambda_runtime
  timeout       = 30
  memory_size   = 512

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  environment {
    variables = {
      DDBtable                            = module.ddb_importer_v1_table.table_name
      AWS_NODEJS_CONNECTION_REUSE_ENABLED = "1"
    }
  }

  tags = {
    Pattern    = "ddb-importer-v1"
    SourcePath = "ddbImporter/v1/importFunction"
  }
}

resource "aws_lambda_permission" "ddb_import_v1_s3" {
  statement_id  = "AllowS3Invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.ddb_import_v1.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = "arn:aws:s3:::${var.project_prefix}-${var.environment}-ddb-importer-v1"
}

# =========================
# DDB Importer v2
# =========================

module "ddb_importer_v2_bucket" {
  source      = "./modules/s3-notification-lambda"
  bucket_name = "${var.project_prefix}-${var.environment}-ddb-importer-v2"
  lambda_notifications = [
    {
      lambda_arn    = aws_lambda_function.ddb_add_to_queue_v2.arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".json"
    }
  ]
  tags = { Pattern = "ddb-importer-v2" }

  depends_on = [aws_lambda_permission.ddb_add_to_queue_v2_s3]
}

module "ddb_importer_v2_queue" {
  source              = "./modules/sqs-lambda"
  queue_name          = "${var.project_prefix}-${var.environment}-ddb-importer-v2-queue"
  consumer_lambda_arn = aws_lambda_function.ddb_loader_v2.arn
  batch_size          = 4
  tags                = { Pattern = "ddb-importer-v2" }
}

module "ddb_importer_v2_table" {
  source     = "./modules/dynamodb"
  table_name = "${var.project_prefix}-${var.environment}-ddb-importer-v2"
  hash_key   = "ID"
  tags       = { Pattern = "ddb-importer-v2" }
}

# IAM Role for v2 AddToQueue Function
module "ddb_importer_v2_add_queue_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-ddb-v2-add-queue-role"
  custom_policy_json = data.aws_iam_policy_document.ddb_v2_add_queue_policy.json
  tags               = { Pattern = "ddb-importer-v2" }
}

data "aws_iam_policy_document" "ddb_v2_add_queue_policy" {
  statement {
    sid       = "SQSSend"
    effect    = "Allow"
    actions   = ["sqs:SendMessage"]
    resources = [module.ddb_importer_v2_queue.queue_arn]
  }
  statement {
    sid    = "S3Read"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:ListBucket",
    ]
    resources = [
      module.ddb_importer_v2_bucket.bucket_arn,
      "${module.ddb_importer_v2_bucket.bucket_arn}/*",
    ]
  }
}

resource "aws_lambda_function" "ddb_add_to_queue_v2" {
  function_name = "${var.project_prefix}-${var.environment}-ddb-v2-add-to-queue"
  role          = module.ddb_importer_v2_add_queue_role.role_arn
  handler       = "app.handler"
  runtime       = var.lambda_runtime
  timeout       = 30
  memory_size   = 256

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  environment {
    variables = {
      SQSqueueName = module.ddb_importer_v2_queue.queue_url
    }
  }

  tags = {
    Pattern    = "ddb-importer-v2"
    SourcePath = "ddbImporter/v2/addToQueueFunction"
  }
}

resource "aws_lambda_permission" "ddb_add_to_queue_v2_s3" {
  statement_id  = "AllowS3Invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.ddb_add_to_queue_v2.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = "arn:aws:s3:::${var.project_prefix}-${var.environment}-ddb-importer-v2"
}

# IAM Role for v2 Loader Function
module "ddb_importer_v2_loader_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-ddb-v2-loader-role"
  custom_policy_json = data.aws_iam_policy_document.ddb_v2_loader_policy.json
  tags               = { Pattern = "ddb-importer-v2" }
}

data "aws_iam_policy_document" "ddb_v2_loader_policy" {
  statement {
    sid    = "DynamoDBAccess"
    effect = "Allow"
    actions = [
      "dynamodb:PutItem",
      "dynamodb:GetItem",
      "dynamodb:UpdateItem",
      "dynamodb:DeleteItem",
      "dynamodb:BatchWriteItem",
    ]
    resources = [module.ddb_importer_v2_table.table_arn]
  }
  statement {
    sid    = "SQSConsume"
    effect = "Allow"
    actions = [
      "sqs:ReceiveMessage",
      "sqs:DeleteMessage",
      "sqs:GetQueueAttributes",
    ]
    resources = [module.ddb_importer_v2_queue.queue_arn]
  }
}

resource "aws_lambda_function" "ddb_loader_v2" {
  function_name                  = "${var.project_prefix}-${var.environment}-ddb-v2-loader"
  role                           = module.ddb_importer_v2_loader_role.role_arn
  handler                        = "app.handler"
  runtime                        = var.lambda_runtime
  timeout                        = 10
  memory_size                    = 128
  reserved_concurrent_executions = 1

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  environment {
    variables = {
      DDBtable                            = module.ddb_importer_v2_table.table_name
      AWS_NODEJS_CONNECTION_REUSE_ENABLED = "1"
    }
  }

  tags = {
    Pattern    = "ddb-importer-v2"
    SourcePath = "ddbImporter/v2/loaderFunction"
  }
}
