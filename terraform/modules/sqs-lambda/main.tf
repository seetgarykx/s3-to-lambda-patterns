# =============================================================================
# Module: sqs-lambda
# Creates an SQS queue with Lambda consumer trigger.
# Enforces encryption at rest with AES-256 (SSE-SQS).
# =============================================================================

resource "aws_sqs_queue" "this" {
  name                       = var.queue_name
  visibility_timeout_seconds = var.visibility_timeout
  message_retention_seconds  = var.message_retention
  sqs_managed_sse_enabled    = true

  tags = merge(var.tags, {
    Module     = "sqs-lambda"
    Encryption = "SSE-SQS"
  })
}

resource "aws_lambda_event_source_mapping" "this" {
  count            = var.consumer_lambda_arn != "" ? 1 : 0
  event_source_arn = aws_sqs_queue.this.arn
  function_name    = var.consumer_lambda_arn
  batch_size       = var.batch_size
  enabled          = true
}
