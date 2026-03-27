###############################################################################
# Lambda Function Module
# Deploys Lambda functions with Singapore residency enforcement
###############################################################################

data "archive_file" "lambda_zip" {
  type        = "zip"
  source_dir  = var.source_dir
  output_path = "${path.module}/../../.build/${var.function_name}.zip"
}

resource "aws_lambda_function" "this" {
  function_name    = var.function_name
  description      = var.description
  role             = var.role_arn
  handler          = var.handler
  runtime          = var.runtime
  timeout          = var.timeout
  memory_size      = var.memory_size
  filename         = data.archive_file.lambda_zip.output_path
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256

  reserved_concurrent_executions = var.reserved_concurrent_executions

  dynamic "ephemeral_storage" {
    for_each = var.ephemeral_storage_size != null ? [1] : []
    content {
      size = var.ephemeral_storage_size
    }
  }

  dynamic "environment" {
    for_each = length(var.environment_variables) > 0 ? [1] : []
    content {
      variables = var.environment_variables
    }
  }

  layers = var.layers

  tags = {
    Name          = var.function_name
    Pattern       = var.pattern_name
    DataResidency = "singapore"
    Region        = "ap-southeast-1"
  }
}

# Allow S3 to invoke this Lambda
resource "aws_lambda_permission" "s3_invoke" {
  count         = var.s3_trigger_bucket_arn != null ? 1 : 0
  statement_id  = "AllowS3Invoke-${var.function_name}"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.this.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = var.s3_trigger_bucket_arn
}

# Allow EventBridge to invoke this Lambda
resource "aws_lambda_permission" "eventbridge_invoke" {
  count         = var.eventbridge_rule_arn != null ? 1 : 0
  statement_id  = "AllowEventBridgeInvoke-${var.function_name}"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.this.function_name
  principal     = "events.amazonaws.com"
  source_arn    = var.eventbridge_rule_arn
}

# Allow SQS to invoke this Lambda (event source mapping)
resource "aws_lambda_event_source_mapping" "sqs_trigger" {
  count            = var.sqs_trigger_arn != null ? 1 : 0
  event_source_arn = var.sqs_trigger_arn
  function_name    = aws_lambda_function.this.arn
  batch_size       = var.sqs_batch_size
  enabled          = true
}
