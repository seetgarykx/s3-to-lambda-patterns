###############################################################################
# SQS Queue Module
# Creates SQS queues with encryption for Singapore residency
###############################################################################

resource "aws_sqs_queue" "this" {
  name                       = var.queue_name
  delay_seconds              = var.delay_seconds
  max_message_size           = var.max_message_size
  message_retention_seconds  = var.message_retention_seconds
  receive_wait_time_seconds  = var.receive_wait_time_seconds
  visibility_timeout_seconds = var.visibility_timeout_seconds

  # AES-256 encryption at rest via SQS-managed keys (SSE-SQS)
  sqs_managed_sse_enabled = true

  tags = {
    Name          = var.queue_name
    Pattern       = var.pattern_name
    DataResidency = "singapore"
    Encryption    = "AES-256"
  }
}

# Dead-letter queue
resource "aws_sqs_queue" "dlq" {
  count                   = var.create_dlq ? 1 : 0
  name                    = "${var.queue_name}-dlq"
  sqs_managed_sse_enabled = true

  tags = {
    Name          = "${var.queue_name}-dlq"
    Pattern       = var.pattern_name
    DataResidency = "singapore"
    Encryption    = "AES-256"
  }
}
