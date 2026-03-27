# =============================================================================
# Pattern: Document Repository
# Migrated from: docrepository/template.yaml
#
# Flow: S3 (documents) → Lambda (PDF/DOCX/JPG processors) → S3 (staging)
#       → Lambda (batching) → S3 (queued) → Lambda (addToQueue)
#       → SQS → Lambda (addToES) → Elasticsearch
#
# Compliance: AES-256, Singapore region lock, least-privilege IAM.
# =============================================================================

# --- S3 Buckets ---
module "docrepo_documents_bucket" {
  source      = "./modules/s3-notification-lambda"
  bucket_name = "${var.project_prefix}-${var.environment}-docrepo-documents"
  lambda_notifications = [
    {
      lambda_arn    = aws_lambda_function.docrepo_process_pdf.arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".pdf"
    },
    {
      lambda_arn    = aws_lambda_function.docrepo_process_docx.arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".docx"
    },
    {
      lambda_arn    = aws_lambda_function.docrepo_process_jpg.arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".jpg"
    },
  ]
  tags = { Pattern = "docrepository" }

  depends_on = [
    aws_lambda_permission.docrepo_pdf_s3,
    aws_lambda_permission.docrepo_docx_s3,
    aws_lambda_permission.docrepo_jpg_s3,
  ]
}

module "docrepo_staging_bucket" {
  source      = "./modules/s3-notification-lambda"
  bucket_name = "${var.project_prefix}-${var.environment}-docrepo-staging"
  lambda_notifications = [
    {
      lambda_arn    = aws_lambda_function.docrepo_batching.arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".txt"
    }
  ]
  tags = { Pattern = "docrepository" }

  depends_on = [aws_lambda_permission.docrepo_batching_s3]
}

module "docrepo_queued_bucket" {
  source      = "./modules/s3-notification-lambda"
  bucket_name = "${var.project_prefix}-${var.environment}-docrepo-queued"
  lambda_notifications = [
    {
      lambda_arn = aws_lambda_function.docrepo_add_to_queue.arn
      events     = ["s3:ObjectCreated:*"]
    }
  ]
  tags = { Pattern = "docrepository" }

  depends_on = [aws_lambda_permission.docrepo_add_to_queue_s3]
}

# --- SQS Queue ---
module "docrepo_queue" {
  source              = "./modules/sqs-lambda"
  queue_name          = "${var.project_prefix}-${var.environment}-docrepo-queue"
  consumer_lambda_arn = aws_lambda_function.docrepo_add_to_es.arn
  batch_size          = 1
  tags                = { Pattern = "docrepository" }
}

# --- IAM Roles ---
module "docrepo_process_pdf_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-docrepo-pdf-role"
  custom_policy_json = data.aws_iam_policy_document.docrepo_processor_policy.json
  tags               = { Pattern = "docrepository" }
}

module "docrepo_process_docx_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-docrepo-docx-role"
  custom_policy_json = data.aws_iam_policy_document.docrepo_processor_policy.json
  tags               = { Pattern = "docrepository" }
}

module "docrepo_process_jpg_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-docrepo-jpg-role"
  custom_policy_json = data.aws_iam_policy_document.docrepo_jpg_policy.json
  tags               = { Pattern = "docrepository" }
}

module "docrepo_batching_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-docrepo-batching-role"
  custom_policy_json = data.aws_iam_policy_document.docrepo_batching_policy.json
  tags               = { Pattern = "docrepository" }
}

module "docrepo_add_to_queue_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-docrepo-queue-role"
  custom_policy_json = data.aws_iam_policy_document.docrepo_add_to_queue_policy.json
  tags               = { Pattern = "docrepository" }
}

module "docrepo_add_to_es_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-docrepo-es-role"
  custom_policy_json = data.aws_iam_policy_document.docrepo_add_to_es_policy.json
  tags               = { Pattern = "docrepository" }
}

module "docrepo_query_es_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-docrepo-query-role"
  custom_policy_json = ""
  tags               = { Pattern = "docrepository" }
}

# --- IAM Policy Documents ---
data "aws_iam_policy_document" "docrepo_processor_policy" {
  statement {
    sid    = "S3ReadDocuments"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:ListBucket",
    ]
    resources = [
      "arn:aws:s3:::${var.project_prefix}-${var.environment}-docrepo-documents",
      "arn:aws:s3:::${var.project_prefix}-${var.environment}-docrepo-documents/*",
    ]
  }
  statement {
    sid    = "S3WriteStaging"
    effect = "Allow"
    actions = [
      "s3:PutObject",
      "s3:GetObject",
      "s3:DeleteObject",
    ]
    resources = [
      "arn:aws:s3:::${var.project_prefix}-${var.environment}-docrepo-staging",
      "arn:aws:s3:::${var.project_prefix}-${var.environment}-docrepo-staging/*",
    ]
  }
}

data "aws_iam_policy_document" "docrepo_jpg_policy" {
  statement {
    sid    = "S3ReadDocuments"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:ListBucket",
    ]
    resources = [
      "arn:aws:s3:::${var.project_prefix}-${var.environment}-docrepo-documents",
      "arn:aws:s3:::${var.project_prefix}-${var.environment}-docrepo-documents/*",
    ]
  }
  statement {
    sid    = "S3WriteQueued"
    effect = "Allow"
    actions = [
      "s3:PutObject",
      "s3:GetObject",
      "s3:DeleteObject",
    ]
    resources = [
      "arn:aws:s3:::${var.project_prefix}-${var.environment}-docrepo-queued",
      "arn:aws:s3:::${var.project_prefix}-${var.environment}-docrepo-queued/*",
    ]
  }
  statement {
    sid    = "RekognitionAccess"
    effect = "Allow"
    actions = [
      "rekognition:DetectLabels",
      "rekognition:DetectText",
    ]
    resources = ["*"]
  }
}

data "aws_iam_policy_document" "docrepo_batching_policy" {
  statement {
    sid    = "S3ReadStaging"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:ListBucket",
    ]
    resources = [
      "arn:aws:s3:::${var.project_prefix}-${var.environment}-docrepo-staging",
      "arn:aws:s3:::${var.project_prefix}-${var.environment}-docrepo-staging/*",
    ]
  }
  statement {
    sid    = "S3WriteQueued"
    effect = "Allow"
    actions = [
      "s3:PutObject",
      "s3:GetObject",
      "s3:DeleteObject",
    ]
    resources = [
      "arn:aws:s3:::${var.project_prefix}-${var.environment}-docrepo-queued",
      "arn:aws:s3:::${var.project_prefix}-${var.environment}-docrepo-queued/*",
    ]
  }
}

data "aws_iam_policy_document" "docrepo_add_to_queue_policy" {
  statement {
    sid       = "SQSSend"
    effect    = "Allow"
    actions   = ["sqs:SendMessage"]
    resources = [module.docrepo_queue.queue_arn]
  }
  statement {
    sid    = "S3ReadQueued"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:ListBucket",
    ]
    resources = [
      "arn:aws:s3:::${var.project_prefix}-${var.environment}-docrepo-queued",
      "arn:aws:s3:::${var.project_prefix}-${var.environment}-docrepo-queued/*",
    ]
  }
}

data "aws_iam_policy_document" "docrepo_add_to_es_policy" {
  statement {
    sid    = "S3ReadQueued"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:ListBucket",
    ]
    resources = [
      "arn:aws:s3:::${var.project_prefix}-${var.environment}-docrepo-queued",
      "arn:aws:s3:::${var.project_prefix}-${var.environment}-docrepo-queued/*",
    ]
  }
  statement {
    sid    = "ComprehendAccess"
    effect = "Allow"
    actions = [
      "comprehend:DetectSentiment",
      "comprehend:DetectEntities",
      "comprehend:DetectKeyPhrases",
      "comprehend:DetectDominantLanguage",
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
    resources = [module.docrepo_queue.queue_arn]
  }
}

# --- Lambda Functions ---
resource "aws_lambda_function" "docrepo_process_pdf" {
  function_name = "${var.project_prefix}-${var.environment}-docrepo-process-pdf"
  role          = module.docrepo_process_pdf_role.role_arn
  handler       = "app.handler"
  runtime       = var.lambda_runtime
  timeout       = 15
  memory_size   = 512

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  environment {
    variables = {
      OutputBucket = "${var.project_prefix}-${var.environment}-docrepo-staging"
    }
  }

  tags = {
    Pattern    = "docrepository"
    SourcePath = "docrepository/processPDF"
  }
}

resource "aws_lambda_function" "docrepo_process_docx" {
  function_name = "${var.project_prefix}-${var.environment}-docrepo-process-docx"
  role          = module.docrepo_process_docx_role.role_arn
  handler       = "app.handler"
  runtime       = var.lambda_runtime
  timeout       = 15
  memory_size   = 512

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  environment {
    variables = {
      OutputBucket = "${var.project_prefix}-${var.environment}-docrepo-staging"
    }
  }

  tags = {
    Pattern    = "docrepository"
    SourcePath = "docrepository/processDOCX"
  }
}

resource "aws_lambda_function" "docrepo_process_jpg" {
  function_name = "${var.project_prefix}-${var.environment}-docrepo-process-jpg"
  role          = module.docrepo_process_jpg_role.role_arn
  handler       = "app.handler"
  runtime       = var.lambda_runtime
  timeout       = 15
  memory_size   = 128

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  environment {
    variables = {
      OutputBucket  = "${var.project_prefix}-${var.environment}-docrepo-queued"
      MaxLabels     = "5"
      MinConfidence = "60"
      language      = "en"
    }
  }

  tags = {
    Pattern    = "docrepository"
    SourcePath = "docrepository/processJPG"
  }
}

resource "aws_lambda_function" "docrepo_batching" {
  function_name = "${var.project_prefix}-${var.environment}-docrepo-batching"
  role          = module.docrepo_batching_role.role_arn
  handler       = "app.handler"
  runtime       = var.lambda_runtime
  timeout       = 15
  memory_size   = 512

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  environment {
    variables = {
      OutputBucket = "${var.project_prefix}-${var.environment}-docrepo-queued"
    }
  }

  tags = {
    Pattern    = "docrepository"
    SourcePath = "docrepository/batchingFunction"
  }
}

resource "aws_lambda_function" "docrepo_add_to_queue" {
  function_name = "${var.project_prefix}-${var.environment}-docrepo-add-to-queue"
  role          = module.docrepo_add_to_queue_role.role_arn
  handler       = "app.handler"
  runtime       = var.lambda_runtime
  timeout       = 15
  memory_size   = 128

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  environment {
    variables = {
      SQSqueueName = module.docrepo_queue.queue_url
    }
  }

  tags = {
    Pattern    = "docrepository"
    SourcePath = "docrepository/addToQueueFunction"
  }
}

resource "aws_lambda_function" "docrepo_add_to_es" {
  function_name                  = "${var.project_prefix}-${var.environment}-docrepo-add-to-es"
  role                           = module.docrepo_add_to_es_role.role_arn
  handler                        = "app.handler"
  runtime                        = var.lambda_runtime
  timeout                        = 10
  memory_size                    = 128
  reserved_concurrent_executions = 1

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  environment {
    variables = {
      domain = var.es_domain_endpoint
    }
  }

  tags = {
    Pattern    = "docrepository"
    SourcePath = "docrepository/addToESindex"
  }
}

resource "aws_lambda_function" "docrepo_query_es" {
  function_name                  = "${var.project_prefix}-${var.environment}-docrepo-query-es"
  role                           = module.docrepo_query_es_role.role_arn
  handler                        = "app.handler"
  runtime                        = var.lambda_runtime
  timeout                        = 10
  memory_size                    = 128
  reserved_concurrent_executions = 1

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  environment {
    variables = {
      domain = var.es_domain_endpoint
    }
  }

  tags = {
    Pattern    = "docrepository"
    SourcePath = "docrepository/queryESindex"
  }
}

# --- Lambda Permissions for S3 ---
resource "aws_lambda_permission" "docrepo_pdf_s3" {
  statement_id  = "AllowS3InvokePDF"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.docrepo_process_pdf.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = "arn:aws:s3:::${var.project_prefix}-${var.environment}-docrepo-documents"
}

resource "aws_lambda_permission" "docrepo_docx_s3" {
  statement_id  = "AllowS3InvokeDOCX"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.docrepo_process_docx.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = "arn:aws:s3:::${var.project_prefix}-${var.environment}-docrepo-documents"
}

resource "aws_lambda_permission" "docrepo_jpg_s3" {
  statement_id  = "AllowS3InvokeJPG"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.docrepo_process_jpg.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = "arn:aws:s3:::${var.project_prefix}-${var.environment}-docrepo-documents"
}

resource "aws_lambda_permission" "docrepo_batching_s3" {
  statement_id  = "AllowS3InvokeBatching"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.docrepo_batching.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = "arn:aws:s3:::${var.project_prefix}-${var.environment}-docrepo-staging"
}

resource "aws_lambda_permission" "docrepo_add_to_queue_s3" {
  statement_id  = "AllowS3InvokeAddQueue"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.docrepo_add_to_queue.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = "arn:aws:s3:::${var.project_prefix}-${var.environment}-docrepo-queued"
}

# --- API Gateway for query endpoint ---
resource "aws_apigatewayv2_api" "docrepo_api" {
  name          = "${var.project_prefix}-${var.environment}-docrepo-api"
  protocol_type = "HTTP"

  tags = { Pattern = "docrepository" }
}

resource "aws_apigatewayv2_stage" "docrepo_default" {
  api_id      = aws_apigatewayv2_api.docrepo_api.id
  name        = "$default"
  auto_deploy = true
}

resource "aws_apigatewayv2_integration" "docrepo_query" {
  api_id                 = aws_apigatewayv2_api.docrepo_api.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.docrepo_query_es.invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "docrepo_get" {
  api_id    = aws_apigatewayv2_api.docrepo_api.id
  route_key = "GET /"
  target    = "integrations/${aws_apigatewayv2_integration.docrepo_query.id}"
}

resource "aws_lambda_permission" "docrepo_apigw" {
  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.docrepo_query_es.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.docrepo_api.execution_arn}/*/*"
}
