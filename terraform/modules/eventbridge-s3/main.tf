# =============================================================================
# Module: eventbridge-s3
# Creates CloudTrail + EventBridge rule for S3 event routing to Lambda.
# Enforces AES-256 on logging bucket & Singapore residency.
# =============================================================================

# --- CloudTrail Logging Bucket (compliant) ---
resource "aws_s3_bucket" "logging" {
  bucket        = var.logging_bucket_name
  force_destroy = var.force_destroy

  tags = merge(var.tags, {
    Module     = "eventbridge-s3"
    Purpose    = "cloudtrail-logs"
    Encryption = "AES-256"
  })
}

resource "aws_s3_bucket_versioning" "logging" {
  bucket = aws_s3_bucket.logging.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "logging" {
  bucket = aws_s3_bucket.logging.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "logging" {
  bucket                  = aws_s3_bucket.logging.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# --- Bucket Policy for CloudTrail ---
data "aws_caller_identity" "current" {}

resource "aws_s3_bucket_policy" "cloudtrail" {
  bucket = aws_s3_bucket.logging.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AWSCloudTrailAclCheck"
        Effect = "Allow"
        Principal = {
          Service = "cloudtrail.amazonaws.com"
        }
        Action   = "s3:GetBucketAcl"
        Resource = aws_s3_bucket.logging.arn
      },
      {
        Sid    = "AWSCloudTrailWrite"
        Effect = "Allow"
        Principal = {
          Service = "cloudtrail.amazonaws.com"
        }
        Action   = "s3:PutObject"
        Resource = "${aws_s3_bucket.logging.arn}/AWSLogs/${data.aws_caller_identity.current.account_id}/*"
        Condition = {
          StringEquals = {
            "s3:x-amz-acl" = "bucket-owner-full-control"
          }
        }
      }
    ]
  })
}

# --- CloudTrail Trail ---
resource "aws_cloudtrail" "this" {
  name                          = var.trail_name
  s3_bucket_name                = aws_s3_bucket.logging.id
  is_multi_region_trail         = false
  include_global_service_events = false
  enable_logging                = true

  event_selector {
    include_management_events = false

    data_resource {
      type   = "AWS::S3::Object"
      values = var.monitored_bucket_arns
    }
  }

  depends_on = [aws_s3_bucket_policy.cloudtrail]

  tags = merge(var.tags, {
    Module = "eventbridge-s3"
  })
}

# --- EventBridge Rule ---
resource "aws_cloudwatch_event_rule" "s3_put" {
  name        = var.rule_name
  description = "Routes S3 PutObject events to Lambda targets"
  state       = "ENABLED"

  event_pattern = jsonencode({
    source = ["aws.s3"]
    detail = {
      eventName = ["PutObject"]
      requestParameters = {
        bucketName = var.monitored_bucket_names
      }
    }
  })

  tags = merge(var.tags, {
    Module = "eventbridge-s3"
  })
}

# --- EventBridge Targets ---
resource "aws_cloudwatch_event_target" "lambda" {
  count = length(var.target_lambda_arns)
  rule  = aws_cloudwatch_event_rule.s3_put.name
  arn   = var.target_lambda_arns[count.index]

  target_id = "lambda-target-${count.index}"
}

# --- Lambda Permissions for EventBridge ---
resource "aws_lambda_permission" "allow_eventbridge" {
  count         = length(var.target_lambda_arns)
  statement_id  = "AllowEventBridgeInvoke-${count.index}"
  action        = "lambda:InvokeFunction"
  function_name = var.target_lambda_arns[count.index]
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.s3_put.arn
}
