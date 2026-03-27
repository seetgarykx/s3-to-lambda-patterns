# =============================================================================
# Pattern: Video Resize with FFmpeg
# Migrated from: resize-video/template.yaml
#
# Flow: S3 (source .mp4) → Lambda (FFmpeg layer, 10GB mem) → S3 (output)
#
# Compliance: AES-256 on all buckets, Singapore region lock, least-privilege IAM.
# =============================================================================

module "video_source_bucket" {
  source      = "./modules/s3-notification-lambda"
  bucket_name = "${var.project_prefix}-${var.environment}-video-source"
  lambda_notifications = [
    {
      lambda_arn    = aws_lambda_function.resize_video.arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".mp4"
    }
  ]
  tags = { Pattern = "resize-video" }

  depends_on = [aws_lambda_permission.resize_video_s3]
}

module "video_output_bucket" {
  source      = "./modules/s3-notification-lambda"
  bucket_name = "${var.project_prefix}-${var.environment}-video-output"
  tags        = { Pattern = "resize-video" }
}

module "resize_video_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-resize-video-role"
  custom_policy_json = data.aws_iam_policy_document.resize_video_policy.json
  tags               = { Pattern = "resize-video" }
}

data "aws_iam_policy_document" "resize_video_policy" {
  statement {
    sid    = "S3ReadSource"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:ListBucket",
    ]
    resources = [
      module.video_source_bucket.bucket_arn,
      "${module.video_source_bucket.bucket_arn}/*",
    ]
  }
  statement {
    sid    = "S3WriteOutput"
    effect = "Allow"
    actions = [
      "s3:PutObject",
      "s3:PutObjectAcl",
    ]
    resources = [
      module.video_output_bucket.bucket_arn,
      "${module.video_output_bucket.bucket_arn}/*",
    ]
  }
}

resource "aws_lambda_function" "resize_video" {
  function_name = "${var.project_prefix}-${var.environment}-resize-video"
  role          = module.resize_video_role.role_arn
  handler       = "app.handler"
  runtime       = var.lambda_runtime
  timeout       = 900
  memory_size   = 10240

  ephemeral_storage {
    size = 10240
  }

  layers = var.ffmpeg_layer_arn != "" ? [var.ffmpeg_layer_arn] : []

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  environment {
    variables = {
      OutputBucketName = module.video_output_bucket.bucket_name
    }
  }

  tags = {
    Pattern    = "resize-video"
    SourcePath = "resize-video/resizeFunction"
  }
}

resource "aws_lambda_permission" "resize_video_s3" {
  statement_id  = "AllowS3Invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.resize_video.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = "arn:aws:s3:::${var.project_prefix}-${var.environment}-video-source"
}
