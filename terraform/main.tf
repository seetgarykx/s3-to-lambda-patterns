###############################################################################
# Main Terraform Configuration
# Migrates all SAM patterns to Terraform with Singapore residency + AES-256
#
# Patterns migrated:
#   1. DynamoDB Importer v1 - Direct S3-to-Lambda-to-DynamoDB
#   2. DynamoDB Importer v2 - S3-to-Lambda-to-SQS-to-Lambda-to-DynamoDB
#   3. EventBridge Integration (1-4) - S3 via CloudTrail to EventBridge
#   4. Document Repository - Multi-stage doc processing pipeline
#   5. Resize Video - FFmpeg-based video transcoding
#   6. Transcription - Audio-to-text with sentiment analysis
#   7. Translation v1 - Direct translation pipeline
#   8. Translation v2 - Queue-based translation pipeline
#   9. Workflow - Step Functions image classification
#  10. Decoupled Doc Repo - EventBridge-based microservice pipeline
###############################################################################

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

###############################################################################
# 1. DynamoDB Importer v1 - S3 -> Lambda -> DynamoDB
###############################################################################

module "ddb_importer_v1_bucket" {
  source       = "./modules/s3"
  bucket_name  = var.ddb_importer_v1_bucket_name
  pattern_name = "ddb-importer-v1"
  lambda_notifications = [
    {
      lambda_arn    = module.ddb_import_function_v1.function_arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".json"
    }
  ]
}

module "ddb_importer_v1_table" {
  source       = "./modules/dynamodb"
  table_name   = "${var.project_prefix}-ddb-importer-v1"
  hash_key     = "ID"
  attributes   = [{ name = "ID", type = "S" }]
  pattern_name = "ddb-importer-v1"
}

module "ddb_importer_v1_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-ddb-importer-v1-role"
  pattern_name = "ddb-importer-v1"
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["dynamodb:PutItem", "dynamodb:UpdateItem", "dynamodb:BatchWriteItem", "dynamodb:GetItem"]
        Resource = [module.ddb_importer_v1_table.table_arn]
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:ListBucket"]
        Resource = [module.ddb_importer_v1_bucket.bucket_arn, "${module.ddb_importer_v1_bucket.bucket_arn}/*"]
      }
    ]
  })
}

module "ddb_import_function_v1" {
  source                = "./modules/lambda"
  function_name         = "${var.project_prefix}-ddb-import-v1"
  description           = "DynamoDB Importer v1 - imports JSON from S3 to DynamoDB"
  role_arn              = module.ddb_importer_v1_role.role_arn
  handler               = "app.handler"
  runtime               = "nodejs18.x"
  timeout               = 30
  memory_size           = 512
  source_dir            = "${path.module}/../ddbImporter/v1/importFunction"
  pattern_name          = "ddb-importer-v1"
  s3_trigger_bucket_arn = module.ddb_importer_v1_bucket.bucket_arn
  environment_variables = {
    DDBtable                            = module.ddb_importer_v1_table.table_name
    AWS_NODEJS_CONNECTION_REUSE_ENABLED = "1"
  }
}

###############################################################################
# 2. DynamoDB Importer v2 - S3 -> Lambda -> SQS -> Lambda -> DynamoDB
###############################################################################

module "ddb_importer_v2_bucket" {
  source       = "./modules/s3"
  bucket_name  = var.ddb_importer_v2_bucket_name
  pattern_name = "ddb-importer-v2"
  lambda_notifications = [
    {
      lambda_arn    = module.ddb_add_to_queue_v2.function_arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".json"
    }
  ]
}

module "ddb_importer_v2_queue" {
  source       = "./modules/sqs"
  queue_name   = "${var.project_prefix}-ddb-importer-v2-queue"
  pattern_name = "ddb-importer-v2"
}

module "ddb_importer_v2_table" {
  source       = "./modules/dynamodb"
  table_name   = "${var.project_prefix}-ddb-importer-v2"
  hash_key     = "ID"
  attributes   = [{ name = "ID", type = "S" }]
  pattern_name = "ddb-importer-v2"
}

module "ddb_v2_add_to_queue_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-ddb-v2-add-queue-role"
  pattern_name = "ddb-importer-v2"
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["sqs:SendMessage"]
        Resource = [module.ddb_importer_v2_queue.queue_arn]
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["${module.ddb_importer_v2_bucket.bucket_arn}/*"]
      }
    ]
  })
}

module "ddb_add_to_queue_v2" {
  source                = "./modules/lambda"
  function_name         = "${var.project_prefix}-ddb-add-queue-v2"
  description           = "DDB Importer v2 - reads S3 object and sends to SQS"
  role_arn              = module.ddb_v2_add_to_queue_role.role_arn
  handler               = "app.handler"
  runtime               = "nodejs18.x"
  timeout               = 30
  memory_size           = 256
  source_dir            = "${path.module}/../ddbImporter/v2/addToQueueFunction"
  pattern_name          = "ddb-importer-v2"
  s3_trigger_bucket_arn = module.ddb_importer_v2_bucket.bucket_arn
  environment_variables = {
    SQSqueueName = module.ddb_importer_v2_queue.queue_url
  }
}

module "ddb_v2_loader_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-ddb-v2-loader-role"
  pattern_name = "ddb-importer-v2"
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["dynamodb:PutItem", "dynamodb:UpdateItem", "dynamodb:BatchWriteItem", "dynamodb:GetItem"]
        Resource = [module.ddb_importer_v2_table.table_arn]
      },
      {
        Effect   = "Allow"
        Action   = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"]
        Resource = [module.ddb_importer_v2_queue.queue_arn]
      }
    ]
  })
}

module "ddb_loader_v2" {
  source                         = "./modules/lambda"
  function_name                  = "${var.project_prefix}-ddb-loader-v2"
  description                    = "DDB Importer v2 - loads items from SQS to DynamoDB"
  role_arn                       = module.ddb_v2_loader_role.role_arn
  handler                        = "app.handler"
  runtime                        = "nodejs18.x"
  timeout                        = 10
  memory_size                    = 128
  source_dir                     = "${path.module}/../ddbImporter/v2/loaderFunction"
  pattern_name                   = "ddb-importer-v2"
  reserved_concurrent_executions = 1
  sqs_trigger_arn                = module.ddb_importer_v2_queue.queue_arn
  sqs_batch_size                 = 4
  environment_variables = {
    DDBtable                            = module.ddb_importer_v2_table.table_name
    AWS_NODEJS_CONNECTION_REUSE_ENABLED = "1"
  }
}

###############################################################################
# 3. EventBridge Pattern 1 - Simple S3 -> CloudTrail -> EventBridge -> Lambda
###############################################################################

module "eb1_source_bucket" {
  source       = "./modules/s3"
  bucket_name  = var.eventbridge_source_bucket_name
  pattern_name = "eventbridge-1"
}

module "eb1_logging_bucket" {
  source       = "./modules/s3"
  bucket_name  = var.eventbridge_logging_bucket_name
  pattern_name = "eventbridge-1"
}

# CloudTrail logging bucket policy for EventBridge pattern
resource "aws_s3_bucket_policy" "eb1_cloudtrail_logging" {
  bucket = module.eb1_logging_bucket.bucket_id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AWSCloudTrailAclCheck"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:GetBucketAcl"
        Resource  = module.eb1_logging_bucket.bucket_arn
      },
      {
        Sid       = "AWSCloudTrailWrite"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = "${module.eb1_logging_bucket.bucket_arn}/AWSLogs/${data.aws_caller_identity.current.account_id}/*"
        Condition = {
          StringEquals = {
            "s3:x-amz-acl" = "bucket-owner-full-control"
          }
        }
      },
      {
        Sid       = "EnforceSSLOnly"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource = [
          module.eb1_logging_bucket.bucket_arn,
          "${module.eb1_logging_bucket.bucket_arn}/*"
        ]
        Condition = {
          Bool = { "aws:SecureTransport" = "false" }
        }
      }
    ]
  })
}

module "eb1_cloudtrail" {
  source            = "./modules/cloudtrail"
  trail_name        = "${var.project_prefix}-eb1-trail"
  logging_bucket_id = module.eb1_logging_bucket.bucket_id
  monitored_s3_arns = ["${module.eb1_source_bucket.bucket_arn}/"]
  pattern_name      = "eventbridge-1"
  depends_on        = [aws_s3_bucket_policy.eb1_cloudtrail_logging]
}

module "eb1_consumer_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-eb1-consumer-role"
  pattern_name = "eventbridge-1"
}

module "eb1_consumer_function" {
  source        = "./modules/lambda"
  function_name = "${var.project_prefix}-eb1-consumer"
  description   = "EventBridge pattern 1 - event consumer"
  role_arn      = module.eb1_consumer_role.role_arn
  handler       = "app.handler"
  runtime       = "nodejs18.x"
  source_dir    = "${path.module}/../eventbridge/1-integration/eventConsumer"
  pattern_name  = "eventbridge-1"
}

module "eb1_event_rule" {
  source       = "./modules/eventbridge"
  rule_name    = "${var.project_prefix}-eb1-s3-putobject"
  description  = "EventBridge rule for S3 PutObject events"
  pattern_name = "eventbridge-1"
  event_pattern = jsonencode({
    source = ["aws.s3"]
    detail = {
      eventName = ["PutObject"]
      requestParameters = {
        bucketName = [var.eventbridge_source_bucket_name]
      }
    }
  })
  target_arns = [module.eb1_consumer_function.function_arn]
}

# Grant EventBridge permission to invoke Lambda
resource "aws_lambda_permission" "eb1_eventbridge" {
  statement_id  = "AllowEB1EventBridge"
  action        = "lambda:InvokeFunction"
  function_name = module.eb1_consumer_function.function_name
  principal     = "events.amazonaws.com"
  source_arn    = module.eb1_event_rule.rule_arn
}

###############################################################################
# 4. EventBridge Pattern 4 - Multi-bucket, Multi-consumer (N-to-M)
###############################################################################

module "eb4_bucket_1" {
  source       = "./modules/s3"
  bucket_name  = "${var.eventbridge_multi_bucket_prefix}-1"
  pattern_name = "eventbridge-4"
}

module "eb4_bucket_2" {
  source       = "./modules/s3"
  bucket_name  = "${var.eventbridge_multi_bucket_prefix}-2"
  pattern_name = "eventbridge-4"
}

module "eb4_bucket_3" {
  source       = "./modules/s3"
  bucket_name  = "${var.eventbridge_multi_bucket_prefix}-3"
  pattern_name = "eventbridge-4"
}

module "eb4_logging_bucket" {
  source       = "./modules/s3"
  bucket_name  = "${var.eventbridge_multi_bucket_prefix}-ct-logs"
  pattern_name = "eventbridge-4"
}

resource "aws_s3_bucket_policy" "eb4_cloudtrail_logging" {
  bucket = module.eb4_logging_bucket.bucket_id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AWSCloudTrailAclCheck"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:GetBucketAcl"
        Resource  = module.eb4_logging_bucket.bucket_arn
      },
      {
        Sid       = "AWSCloudTrailWrite"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = "${module.eb4_logging_bucket.bucket_arn}/AWSLogs/${data.aws_caller_identity.current.account_id}/*"
        Condition = {
          StringEquals = { "s3:x-amz-acl" = "bucket-owner-full-control" }
        }
      },
      {
        Sid       = "EnforceSSLOnly"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource  = [module.eb4_logging_bucket.bucket_arn, "${module.eb4_logging_bucket.bucket_arn}/*"]
        Condition = { Bool = { "aws:SecureTransport" = "false" } }
      }
    ]
  })
}

module "eb4_cloudtrail" {
  source            = "./modules/cloudtrail"
  trail_name        = "${var.project_prefix}-eb4-trail"
  logging_bucket_id = module.eb4_logging_bucket.bucket_id
  monitored_s3_arns = [
    "${module.eb4_bucket_1.bucket_arn}/",
    "${module.eb4_bucket_2.bucket_arn}/",
    "${module.eb4_bucket_3.bucket_arn}/"
  ]
  pattern_name = "eventbridge-4"
  depends_on   = [aws_s3_bucket_policy.eb4_cloudtrail_logging]
}

module "eb4_consumer_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-eb4-consumer-role"
  pattern_name = "eventbridge-4"
}

module "eb4_consumer_1" {
  source        = "./modules/lambda"
  function_name = "${var.project_prefix}-eb4-consumer-1"
  description   = "EventBridge pattern 4 - consumer 1"
  role_arn      = module.eb4_consumer_role.role_arn
  source_dir    = "${path.module}/../eventbridge/4-multi-multi/eventConsumer1"
  pattern_name  = "eventbridge-4"
}

module "eb4_consumer_2" {
  source        = "./modules/lambda"
  function_name = "${var.project_prefix}-eb4-consumer-2"
  description   = "EventBridge pattern 4 - consumer 2"
  role_arn      = module.eb4_consumer_role.role_arn
  source_dir    = "${path.module}/../eventbridge/4-multi-multi/eventConsumer2"
  pattern_name  = "eventbridge-4"
}

module "eb4_consumer_3" {
  source        = "./modules/lambda"
  function_name = "${var.project_prefix}-eb4-consumer-3"
  description   = "EventBridge pattern 4 - consumer 3"
  role_arn      = module.eb4_consumer_role.role_arn
  source_dir    = "${path.module}/../eventbridge/4-multi-multi/eventConsumer3"
  pattern_name  = "eventbridge-4"
}

module "eb4_event_rule" {
  source       = "./modules/eventbridge"
  rule_name    = "${var.project_prefix}-eb4-s3-putobject"
  description  = "N-to-M multi-bucket multi-consumer pattern"
  pattern_name = "eventbridge-4"
  event_pattern = jsonencode({
    source = ["aws.s3"]
    detail = {
      eventName = ["PutObject"]
      requestParameters = {
        bucketName = [
          "${var.eventbridge_multi_bucket_prefix}-1",
          "${var.eventbridge_multi_bucket_prefix}-2",
          "${var.eventbridge_multi_bucket_prefix}-3"
        ]
      }
    }
  })
  target_arns = [
    module.eb4_consumer_1.function_arn,
    module.eb4_consumer_2.function_arn,
    module.eb4_consumer_3.function_arn
  ]
}

###############################################################################
# 5. Document Repository - Multi-stage processing pipeline
###############################################################################

module "docrepo_documents_bucket" {
  source       = "./modules/s3"
  bucket_name  = var.docrepo_documents_bucket_name
  pattern_name = "docrepository"
  lambda_notifications = [
    {
      lambda_arn    = module.docrepo_process_jpg.function_arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".jpg"
    },
    {
      lambda_arn    = module.docrepo_process_docx.function_arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".docx"
    },
    {
      lambda_arn    = module.docrepo_process_pdf.function_arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".pdf"
    }
  ]
}

module "docrepo_staging_bucket" {
  source       = "./modules/s3"
  bucket_name  = var.docrepo_staging_bucket_name
  pattern_name = "docrepository"
  lambda_notifications = [
    {
      lambda_arn    = module.docrepo_batching.function_arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".txt"
    }
  ]
}

module "docrepo_queued_bucket" {
  source       = "./modules/s3"
  bucket_name  = var.docrepo_queued_bucket_name
  pattern_name = "docrepository"
  lambda_notifications = [
    {
      lambda_arn = module.docrepo_add_to_queue.function_arn
      events     = ["s3:ObjectCreated:*"]
    }
  ]
}

module "docrepo_sqs_queue" {
  source       = "./modules/sqs"
  queue_name   = "${var.project_prefix}-docrepo-queue"
  pattern_name = "docrepository"
}

# --- Doc Repo IAM Roles ---
module "docrepo_process_jpg_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-docrepo-jpg-role"
  pattern_name = "docrepository"
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["${module.docrepo_documents_bucket.bucket_arn}/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = ["${module.docrepo_queued_bucket.bucket_arn}/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["rekognition:DetectLabels", "rekognition:DetectText"]
        Resource = ["*"]
      }
    ]
  })
}

module "docrepo_process_docx_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-docrepo-docx-role"
  pattern_name = "docrepository"
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["${module.docrepo_documents_bucket.bucket_arn}/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = ["${module.docrepo_staging_bucket.bucket_arn}/*"]
      }
    ]
  })
}

module "docrepo_process_pdf_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-docrepo-pdf-role"
  pattern_name = "docrepository"
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["${module.docrepo_documents_bucket.bucket_arn}/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = ["${module.docrepo_staging_bucket.bucket_arn}/*"]
      }
    ]
  })
}

module "docrepo_batching_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-docrepo-batch-role"
  pattern_name = "docrepository"
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["${module.docrepo_staging_bucket.bucket_arn}/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = ["${module.docrepo_queued_bucket.bucket_arn}/*"]
      }
    ]
  })
}

module "docrepo_add_to_queue_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-docrepo-queue-role"
  pattern_name = "docrepository"
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["sqs:SendMessage"]
        Resource = [module.docrepo_sqs_queue.queue_arn]
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["${module.docrepo_queued_bucket.bucket_arn}/*"]
      }
    ]
  })
}

module "docrepo_add_to_es_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-docrepo-es-role"
  pattern_name = "docrepository"
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["${module.docrepo_queued_bucket.bucket_arn}/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["comprehend:DetectSentiment", "comprehend:DetectEntities", "comprehend:DetectKeyPhrases"]
        Resource = ["*"]
      },
      {
        Effect   = "Allow"
        Action   = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"]
        Resource = [module.docrepo_sqs_queue.queue_arn]
      }
    ]
  })
}

# --- Doc Repo Lambda Functions ---
module "docrepo_process_jpg" {
  source                = "./modules/lambda"
  function_name         = "${var.project_prefix}-docrepo-process-jpg"
  description           = "Processes JPG images via Rekognition"
  role_arn              = module.docrepo_process_jpg_role.role_arn
  memory_size           = 128
  source_dir            = "${path.module}/../docrepository/processJPG"
  pattern_name          = "docrepository"
  s3_trigger_bucket_arn = module.docrepo_documents_bucket.bucket_arn
  environment_variables = {
    OutputBucket  = var.docrepo_queued_bucket_name
    MaxLabels     = "5"
    MinConfidence = "60"
    language      = "en"
  }
}

module "docrepo_process_docx" {
  source                = "./modules/lambda"
  function_name         = "${var.project_prefix}-docrepo-process-docx"
  description           = "Processes DOCX documents"
  role_arn              = module.docrepo_process_docx_role.role_arn
  memory_size           = 512
  source_dir            = "${path.module}/../docrepository/processDOCX"
  pattern_name          = "docrepository"
  s3_trigger_bucket_arn = module.docrepo_documents_bucket.bucket_arn
  environment_variables = {
    OutputBucket = var.docrepo_staging_bucket_name
    language     = "en"
  }
}

module "docrepo_process_pdf" {
  source                = "./modules/lambda"
  function_name         = "${var.project_prefix}-docrepo-process-pdf"
  description           = "Processes PDF documents"
  role_arn              = module.docrepo_process_pdf_role.role_arn
  memory_size           = 512
  source_dir            = "${path.module}/../docrepository/processPDF"
  pattern_name          = "docrepository"
  s3_trigger_bucket_arn = module.docrepo_documents_bucket.bucket_arn
  environment_variables = {
    OutputBucket = var.docrepo_staging_bucket_name
    language     = "en"
  }
}

module "docrepo_batching" {
  source                = "./modules/lambda"
  function_name         = "${var.project_prefix}-docrepo-batching"
  description           = "Batches text files for Elasticsearch indexing"
  role_arn              = module.docrepo_batching_role.role_arn
  memory_size           = 512
  source_dir            = "${path.module}/../docrepository/batchingFunction"
  pattern_name          = "docrepository"
  s3_trigger_bucket_arn = module.docrepo_staging_bucket.bucket_arn
  environment_variables = {
    OutputBucket = var.docrepo_queued_bucket_name
    language     = "en"
  }
}

module "docrepo_add_to_queue" {
  source                = "./modules/lambda"
  function_name         = "${var.project_prefix}-docrepo-add-queue"
  description           = "Queues documents for ES indexing"
  role_arn              = module.docrepo_add_to_queue_role.role_arn
  memory_size           = 128
  timeout               = 15
  source_dir            = "${path.module}/../docrepository/addToQueueFunction"
  pattern_name          = "docrepository"
  s3_trigger_bucket_arn = module.docrepo_queued_bucket.bucket_arn
  environment_variables = {
    SQSqueueName = module.docrepo_sqs_queue.queue_url
    language     = "en"
  }
}

module "docrepo_add_to_es" {
  source                         = "./modules/lambda"
  function_name                  = "${var.project_prefix}-docrepo-add-es"
  description                    = "Indexes documents into Elasticsearch"
  role_arn                       = module.docrepo_add_to_es_role.role_arn
  memory_size                    = 128
  timeout                        = 10
  source_dir                     = "${path.module}/../docrepository/addToESindex"
  pattern_name                   = "docrepository"
  reserved_concurrent_executions = 1
  sqs_trigger_arn                = module.docrepo_sqs_queue.queue_arn
  sqs_batch_size                 = 1
  environment_variables = {
    domain   = var.elasticsearch_domain
    language = "en"
  }
}

###############################################################################
# 6. Resize Video - S3 -> Lambda (FFmpeg) -> S3
###############################################################################

module "video_source_bucket" {
  source       = "./modules/s3"
  bucket_name  = var.video_source_bucket_name
  pattern_name = "resize-video"
  lambda_notifications = [
    {
      lambda_arn    = module.video_resize_function.function_arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".mp4"
    }
  ]
}

module "video_output_bucket" {
  source       = "./modules/s3"
  bucket_name  = var.video_output_bucket_name
  pattern_name = "resize-video"
}

module "video_resize_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-video-resize-role"
  pattern_name = "resize-video"
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["${module.video_source_bucket.bucket_arn}/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = ["${module.video_output_bucket.bucket_arn}/*"]
      }
    ]
  })
}

module "video_resize_function" {
  source                 = "./modules/lambda"
  function_name          = "${var.project_prefix}-video-resize"
  description            = "Resizes video files using FFmpeg Lambda Layer"
  role_arn               = module.video_resize_role.role_arn
  handler                = "app.handler"
  runtime                = "nodejs18.x"
  timeout                = 900
  memory_size            = 10240
  source_dir             = "${path.module}/../resize-video/resizeFunction"
  pattern_name           = "resize-video"
  s3_trigger_bucket_arn  = module.video_source_bucket.bucket_arn
  ephemeral_storage_size = 10240
  layers                 = var.ffmpeg_layer_arn != "" ? [var.ffmpeg_layer_arn] : []
  environment_variables = {
    OutputBucketName = var.video_output_bucket_name
  }
}

###############################################################################
# 7. Transcription - S3 -> Lambda (Transcribe + Comprehend) -> DynamoDB
###############################################################################

module "transcription_bucket" {
  source       = "./modules/s3"
  bucket_name  = var.transcription_bucket_name
  pattern_name = "transcription"
  lambda_notifications = [
    {
      lambda_arn    = module.transcribe_function.function_arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".mp3"
    },
    {
      lambda_arn    = module.sentiment_function.function_arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".json"
    }
  ]
}

module "transcription_ddb_table" {
  source       = "./modules/dynamodb"
  table_name   = "${var.project_prefix}-transcription-results"
  hash_key     = "partitionKey"
  attributes   = [{ name = "partitionKey", type = "S" }]
  pattern_name = "transcription"
}

module "transcribe_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-transcribe-role"
  pattern_name = "transcription"
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject"]
        Resource = ["${module.transcription_bucket.bucket_arn}/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["transcribe:StartTranscriptionJob"]
        Resource = ["*"]
      },
      {
        Effect   = "Allow"
        Action   = ["cloudwatch:GetMetricStatistics", "cloudwatch:ListMetrics"]
        Resource = ["*"]
      }
    ]
  })
}

module "sentiment_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-sentiment-role"
  pattern_name = "transcription"
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["${module.transcription_bucket.bucket_arn}/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["dynamodb:PutItem", "dynamodb:UpdateItem"]
        Resource = [module.transcription_ddb_table.table_arn]
      },
      {
        Effect   = "Allow"
        Action   = ["comprehend:DetectSentiment"]
        Resource = ["*"]
      }
    ]
  })
}

module "transcribe_function" {
  source                = "./modules/lambda"
  function_name         = "${var.project_prefix}-transcribe"
  description           = "Starts transcription jobs for audio files"
  role_arn              = module.transcribe_role.role_arn
  memory_size           = 128
  timeout               = 10
  source_dir            = "${path.module}/../transcription/transcribeFunction"
  pattern_name          = "transcription"
  s3_trigger_bucket_arn = module.transcription_bucket.bucket_arn
}

module "sentiment_function" {
  source                = "./modules/lambda"
  function_name         = "${var.project_prefix}-sentiment"
  description           = "Analyzes transcription sentiment"
  role_arn              = module.sentiment_role.role_arn
  memory_size           = 128
  timeout               = 10
  source_dir            = "${path.module}/../transcription/sentimentFunction"
  pattern_name          = "transcription"
  s3_trigger_bucket_arn = module.transcription_bucket.bucket_arn
  environment_variables = {
    DDBtable = module.transcription_ddb_table.table_name
  }
}

###############################################################################
# 8. Translation v1 - S3 -> Lambda (Translate) -> S3
###############################################################################

module "translation_v1_bucket" {
  source       = "./modules/s3"
  bucket_name  = var.translation_v1_bucket_name
  pattern_name = "translation-v1"
  lambda_notifications = [
    {
      lambda_arn    = module.translator_v1_function.function_arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".txt"
    }
  ]
}

module "batching_v1_bucket" {
  source       = "./modules/s3"
  bucket_name  = var.batching_v1_bucket_name
  pattern_name = "translation-v1"
  lambda_notifications = [
    {
      lambda_arn    = module.batching_v1_function.function_arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".txt"
    }
  ]
}

module "translator_v1_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-translator-v1-role"
  pattern_name = "translation-v1"
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject"]
        Resource = ["${module.translation_v1_bucket.bucket_arn}/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["translate:TranslateText"]
        Resource = ["*"]
      },
      {
        Effect   = "Allow"
        Action   = ["comprehend:DetectDominantLanguage"]
        Resource = ["*"]
      }
    ]
  })
}

module "batching_v1_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-batching-v1-role"
  pattern_name = "translation-v1"
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["${module.batching_v1_bucket.bucket_arn}/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = ["${module.translation_v1_bucket.bucket_arn}/*"]
      }
    ]
  })
}

module "translator_v1_function" {
  source                = "./modules/lambda"
  function_name         = "${var.project_prefix}-translator-v1"
  description           = "Translates text documents"
  role_arn              = module.translator_v1_role.role_arn
  memory_size           = 128
  source_dir            = "${path.module}/../translation/v1/translatorFunction"
  pattern_name          = "translation-v1"
  s3_trigger_bucket_arn = module.translation_v1_bucket.bucket_arn
  environment_variables = {
    targetLanguage = var.target_language
  }
}

module "batching_v1_function" {
  source                = "./modules/lambda"
  function_name         = "${var.project_prefix}-batching-v1"
  description           = "Batches text files for translation"
  role_arn              = module.batching_v1_role.role_arn
  memory_size           = 512
  source_dir            = "${path.module}/../translation/v1/batchingFunction"
  pattern_name          = "translation-v1"
  s3_trigger_bucket_arn = module.batching_v1_bucket.bucket_arn
  environment_variables = {
    OutputBucket = var.translation_v1_bucket_name
  }
}

###############################################################################
# 9. Translation v2 - S3 -> Lambda -> SQS -> Lambda (Translate) -> S3/DDB
###############################################################################

module "translation_v2_bucket" {
  source       = "./modules/s3"
  bucket_name  = var.translation_v2_bucket_name
  pattern_name = "translation-v2"
  lambda_notifications = [
    {
      lambda_arn    = module.add_to_queue_v2_function.function_arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".txt"
    }
  ]
}

module "batching_v2_bucket" {
  source       = "./modules/s3"
  bucket_name  = var.batching_v2_bucket_name
  pattern_name = "translation-v2"
  lambda_notifications = [
    {
      lambda_arn    = module.batching_v2_function.function_arn
      events        = ["s3:ObjectCreated:*"]
      filter_suffix = ".txt"
    }
  ]
}

module "results_v2_bucket" {
  source       = "./modules/s3"
  bucket_name  = var.results_v2_bucket_name
  pattern_name = "translation-v2"
}

module "translation_v2_queue" {
  source       = "./modules/sqs"
  queue_name   = "${var.project_prefix}-translation-v2-queue"
  pattern_name = "translation-v2"
}

module "translation_v2_ddb_table" {
  source     = "./modules/dynamodb"
  table_name = "${var.project_prefix}-translation-v2"
  hash_key   = "ID"
  range_key  = "Language"
  attributes = [
    { name = "ID", type = "S" },
    { name = "Language", type = "S" }
  ]
  pattern_name = "translation-v2"
}

module "translator_v2_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-translator-v2-role"
  pattern_name = "translation-v2"
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["dynamodb:PutItem", "dynamodb:UpdateItem"]
        Resource = [module.translation_v2_ddb_table.table_arn]
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["${module.translation_v2_bucket.bucket_arn}/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = ["${module.results_v2_bucket.bucket_arn}/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["translate:TranslateText"]
        Resource = ["*"]
      },
      {
        Effect   = "Allow"
        Action   = ["comprehend:DetectDominantLanguage"]
        Resource = ["*"]
      },
      {
        Effect   = "Allow"
        Action   = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"]
        Resource = [module.translation_v2_queue.queue_arn]
      }
    ]
  })
}

module "add_to_queue_v2_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-add-queue-v2-role"
  pattern_name = "translation-v2"
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["sqs:SendMessage"]
        Resource = [module.translation_v2_queue.queue_arn]
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["${module.translation_v2_bucket.bucket_arn}/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["dynamodb:PutItem", "dynamodb:UpdateItem"]
        Resource = [module.translation_v2_ddb_table.table_arn]
      }
    ]
  })
}

module "batching_v2_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-batching-v2-role"
  pattern_name = "translation-v2"
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["${module.batching_v2_bucket.bucket_arn}/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = ["${module.translation_v2_bucket.bucket_arn}/*"]
      }
    ]
  })
}

module "translator_v2_function" {
  source                         = "./modules/lambda"
  function_name                  = "${var.project_prefix}-translator-v2"
  description                    = "Queue-driven translation function"
  role_arn                       = module.translator_v2_role.role_arn
  memory_size                    = 128
  timeout                        = 10
  source_dir                     = "${path.module}/../translation/v2/translatorFunction"
  pattern_name                   = "translation-v2"
  reserved_concurrent_executions = 1
  sqs_trigger_arn                = module.translation_v2_queue.queue_arn
  sqs_batch_size                 = 1
  environment_variables = {
    DDBtable                            = module.translation_v2_ddb_table.table_name
    AWS_NODEJS_CONNECTION_REUSE_ENABLED = "1"
    OutputBucket                        = var.results_v2_bucket_name
  }
}

module "add_to_queue_v2_function" {
  source                = "./modules/lambda"
  function_name         = "${var.project_prefix}-add-queue-v2"
  description           = "Enqueues translation tasks to SQS"
  role_arn              = module.add_to_queue_v2_role.role_arn
  memory_size           = 128
  timeout               = 15
  source_dir            = "${path.module}/../translation/v2/addToQueueFunction"
  pattern_name          = "translation-v2"
  s3_trigger_bucket_arn = module.translation_v2_bucket.bucket_arn
  environment_variables = {
    SQSqueueName                        = module.translation_v2_queue.queue_url
    targetLanguage                      = var.target_language
    DDBtable                            = module.translation_v2_ddb_table.table_name
    AWS_NODEJS_CONNECTION_REUSE_ENABLED = "1"
  }
}

module "batching_v2_function" {
  source                = "./modules/lambda"
  function_name         = "${var.project_prefix}-batching-v2"
  description           = "Batches text files for translation v2"
  role_arn              = module.batching_v2_role.role_arn
  memory_size           = 512
  source_dir            = "${path.module}/../translation/v2/batchingFunction"
  pattern_name          = "translation-v2"
  s3_trigger_bucket_arn = module.batching_v2_bucket.bucket_arn
  environment_variables = {
    OutputBucket = var.translation_v2_bucket_name
  }
}

###############################################################################
# 10. Workflow - S3 -> Lambda -> Step Functions -> Lambda(s)
###############################################################################

module "workflow_bucket" {
  source       = "./modules/s3"
  bucket_name  = var.workflow_bucket_name
  pattern_name = "workflow"
  lambda_notifications = [
    {
      lambda_arn = module.workflow_start_function.function_arn
      events     = ["s3:ObjectCreated:*"]
    }
  ]
}

module "workflow_decider_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-workflow-decider-role"
  pattern_name = "workflow"
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["${module.workflow_bucket.bucket_arn}/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["rekognition:DetectLabels"]
        Resource = ["*"]
      }
    ]
  })
}

module "workflow_result_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-workflow-result-role"
  pattern_name = "workflow"
}

module "workflow_decider_function" {
  source        = "./modules/lambda"
  function_name = "${var.project_prefix}-workflow-decider"
  description   = "Rekognition-based image classification decider"
  role_arn      = module.workflow_decider_role.role_arn
  memory_size   = 128
  source_dir    = "${path.module}/../workflow/deciderFunction"
  pattern_name  = "workflow"
  environment_variables = {
    requiredLabels = "Cat Mammal"
    minConfidence  = "70"
  }
}

module "workflow_match_function" {
  source        = "./modules/lambda"
  function_name = "${var.project_prefix}-workflow-match"
  description   = "Handles match results from image classification"
  role_arn      = module.workflow_result_role.role_arn
  handler       = "match.handler"
  source_dir    = "${path.module}/../workflow/resultFunction"
  pattern_name  = "workflow"
}

module "workflow_nomatch_function" {
  source        = "./modules/lambda"
  function_name = "${var.project_prefix}-workflow-nomatch"
  description   = "Handles no-match results from image classification"
  role_arn      = module.workflow_result_role.role_arn
  handler       = "noMatch.handler"
  source_dir    = "${path.module}/../workflow/resultFunction"
  pattern_name  = "workflow"
}

module "workflow_state_machine" {
  source             = "./modules/stepfunctions"
  state_machine_name = "${var.project_prefix}-matcher"
  role_arn           = null
  pattern_name       = "workflow"
  lambda_arns = [
    module.workflow_decider_function.function_arn,
    module.workflow_match_function.function_arn,
    module.workflow_nomatch_function.function_arn
  ]
  definition = jsonencode({
    Comment = "Does this match or not?"
    StartAt = "Decider"
    States = {
      Decider = {
        Type     = "Task"
        Resource = module.workflow_decider_function.function_arn
        Next     = "ChoiceState"
      }
      ChoiceState = {
        Type = "Choice"
        Choices = [
          {
            Variable     = "$"
            StringEquals = "Match"
            Next         = "MatchFound"
          },
          {
            Variable     = "$"
            StringEquals = "NoMatch"
            Next         = "NoMatchFound"
          }
        ]
        Default = "Unknown"
      }
      MatchFound = {
        Type     = "Task"
        Resource = module.workflow_match_function.function_arn
        Next     = "NextState"
      }
      NoMatchFound = {
        Type     = "Task"
        Resource = module.workflow_nomatch_function.function_arn
        Next     = "NextState"
      }
      Unknown = {
        Type  = "Fail"
        Error = "DefaultStateError"
        Cause = "Failed test!"
      }
      NextState = {
        Type = "Pass"
        End  = true
      }
    }
  })
}

module "workflow_start_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-workflow-start-role"
  pattern_name = "workflow"
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject"]
        Resource = ["${module.workflow_bucket.bucket_arn}/*"]
      },
      {
        Effect   = "Allow"
        Action   = ["states:StartExecution"]
        Resource = [module.workflow_state_machine.state_machine_arn]
      }
    ]
  })
}

module "workflow_start_function" {
  source                = "./modules/lambda"
  function_name         = "${var.project_prefix}-workflow-start"
  description           = "Starts Step Functions execution on S3 upload"
  role_arn              = module.workflow_start_role.role_arn
  source_dir            = "${path.module}/../workflow/StartExecutionFunction"
  pattern_name          = "workflow"
  s3_trigger_bucket_arn = module.workflow_bucket.bucket_arn
  environment_variables = {
    stateMachineArn = module.workflow_state_machine.state_machine_arn
  }
}

###############################################################################
# 11. Decoupled Doc Repo - EventBridge-based microservice pipeline
###############################################################################

module "decoupled_dept1_bucket" {
  source       = "./modules/s3"
  bucket_name  = var.decoupled_dept1_bucket_name
  pattern_name = "decoupled-docrepo"
}

module "decoupled_dept2_bucket" {
  source       = "./modules/s3"
  bucket_name  = var.decoupled_dept2_bucket_name
  pattern_name = "decoupled-docrepo"
}

module "decoupled_dept3_bucket" {
  source       = "./modules/s3"
  bucket_name  = var.decoupled_dept3_bucket_name
  pattern_name = "decoupled-docrepo"
}

module "decoupled_logging_bucket" {
  source       = "./modules/s3"
  bucket_name  = var.decoupled_logging_bucket_name
  pattern_name = "decoupled-docrepo"
}

resource "aws_s3_bucket_policy" "decoupled_cloudtrail_logging" {
  bucket = module.decoupled_logging_bucket.bucket_id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AWSCloudTrailAclCheck"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:GetBucketAcl"
        Resource  = module.decoupled_logging_bucket.bucket_arn
      },
      {
        Sid       = "AWSCloudTrailWrite"
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = "${module.decoupled_logging_bucket.bucket_arn}/AWSLogs/${data.aws_caller_identity.current.account_id}/*"
        Condition = {
          StringEquals = { "s3:x-amz-acl" = "bucket-owner-full-control" }
        }
      },
      {
        Sid       = "EnforceSSLOnly"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource  = [module.decoupled_logging_bucket.bucket_arn, "${module.decoupled_logging_bucket.bucket_arn}/*"]
        Condition = { Bool = { "aws:SecureTransport" = "false" } }
      }
    ]
  })
}

module "decoupled_cloudtrail" {
  source            = "./modules/cloudtrail"
  trail_name        = "${var.project_prefix}-decoupled-trail"
  logging_bucket_id = module.decoupled_logging_bucket.bucket_id
  monitored_s3_arns = [
    "${module.decoupled_dept1_bucket.bucket_arn}/",
    "${module.decoupled_dept2_bucket.bucket_arn}/",
    "${module.decoupled_dept3_bucket.bucket_arn}/"
  ]
  pattern_name = "decoupled-docrepo"
  depends_on   = [aws_s3_bucket_policy.decoupled_cloudtrail_logging]
}

# S3 read policy for decoupled doc repo functions
resource "aws_iam_policy" "decoupled_s3_read" {
  name = "${var.project_prefix}-decoupled-s3-read"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = ["s3:GetObject", "s3:ListBucket", "s3:GetBucketLocation", "s3:GetObjectVersion"]
        Resource = [
          "${module.decoupled_dept1_bucket.bucket_arn}/*",
          "${module.decoupled_dept2_bucket.bucket_arn}/*",
          "${module.decoupled_dept3_bucket.bucket_arn}/*"
        ]
      }
    ]
  })
}

# Parser function
module "decoupled_parser_role" {
  source              = "./modules/iam"
  role_name           = "${var.project_prefix}-decoupled-parser-role"
  pattern_name        = "decoupled-docrepo"
  managed_policy_arns = [aws_iam_policy.decoupled_s3_read.arn]
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["events:PutEvents"]
        Resource = ["*"]
      }
    ]
  })
}

module "decoupled_parser_function" {
  source        = "./modules/lambda"
  function_name = "${var.project_prefix}-decoupled-parser"
  description   = "Parses S3 events and emits custom EventBridge events"
  role_arn      = module.decoupled_parser_role.role_arn
  timeout       = 5
  memory_size   = 128
  source_dir    = "${path.module}/../decoupled-docrepo/parseS3event/parserFunction"
  pattern_name  = "decoupled-docrepo"
}

module "decoupled_parser_event_rule" {
  source       = "./modules/eventbridge"
  rule_name    = "${var.project_prefix}-decoupled-parser-rule"
  description  = "Routes S3 PutObject events to parser function"
  pattern_name = "decoupled-docrepo"
  event_pattern = jsonencode({
    source = ["aws.s3"]
    detail = {
      eventName = ["PutObject"]
      requestParameters = {
        bucketName = [
          var.decoupled_dept1_bucket_name,
          var.decoupled_dept2_bucket_name,
          var.decoupled_dept3_bucket_name
        ]
      }
    }
  })
  target_arns = [module.decoupled_parser_function.function_arn]
}

resource "aws_lambda_permission" "decoupled_parser_eb" {
  statement_id  = "AllowDecoupledParserEB"
  action        = "lambda:InvokeFunction"
  function_name = module.decoupled_parser_function.function_name
  principal     = "events.amazonaws.com"
  source_arn    = module.decoupled_parser_event_rule.rule_arn
}

# Converter functions (PDF, DOCX)
module "decoupled_converter_role" {
  source              = "./modules/iam"
  role_name           = "${var.project_prefix}-decoupled-converter-role"
  pattern_name        = "decoupled-docrepo"
  managed_policy_arns = [aws_iam_policy.decoupled_s3_read.arn]
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["events:PutEvents"]
        Resource = ["*"]
      }
    ]
  })
}

module "decoupled_process_pdf" {
  source        = "./modules/lambda"
  function_name = "${var.project_prefix}-decoupled-pdf"
  description   = "Converts PDF documents in decoupled pipeline"
  role_arn      = module.decoupled_converter_role.role_arn
  timeout       = 15
  memory_size   = 512
  source_dir    = "${path.module}/../decoupled-docrepo/converters/processPDF"
  pattern_name  = "decoupled-docrepo"
}

module "decoupled_process_docx" {
  source        = "./modules/lambda"
  function_name = "${var.project_prefix}-decoupled-docx"
  description   = "Converts DOCX documents in decoupled pipeline"
  role_arn      = module.decoupled_converter_role.role_arn
  timeout       = 15
  memory_size   = 512
  source_dir    = "${path.module}/../decoupled-docrepo/converters/processDOCX"
  pattern_name  = "decoupled-docrepo"
}

module "decoupled_pdf_event_rule" {
  source       = "./modules/eventbridge"
  rule_name    = "${var.project_prefix}-decoupled-pdf-rule"
  description  = "Routes PDF events to converter"
  pattern_name = "decoupled-docrepo"
  event_pattern = jsonencode({
    source      = ["docRepo.s3"]
    detail-type = ["PutObject"]
    detail      = { type = ["pdf"] }
  })
  target_arns = [module.decoupled_process_pdf.function_arn]
}

module "decoupled_docx_event_rule" {
  source       = "./modules/eventbridge"
  rule_name    = "${var.project_prefix}-decoupled-docx-rule"
  description  = "Routes DOCX events to converter"
  pattern_name = "decoupled-docrepo"
  event_pattern = jsonencode({
    source      = ["docRepo.s3"]
    detail-type = ["PutObject"]
    detail      = { type = ["docx"] }
  })
  target_arns = [module.decoupled_process_docx.function_arn]
}

resource "aws_lambda_permission" "decoupled_pdf_eb" {
  statement_id  = "AllowDecoupledPdfEB"
  action        = "lambda:InvokeFunction"
  function_name = module.decoupled_process_pdf.function_name
  principal     = "events.amazonaws.com"
  source_arn    = module.decoupled_pdf_event_rule.rule_arn
}

resource "aws_lambda_permission" "decoupled_docx_eb" {
  statement_id  = "AllowDecoupledDocxEB"
  action        = "lambda:InvokeFunction"
  function_name = module.decoupled_process_docx.function_name
  principal     = "events.amazonaws.com"
  source_arn    = module.decoupled_docx_event_rule.rule_arn
}

# Analyzer functions (Text, Image)
module "decoupled_analyzer_text_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-decoupled-analyze-text-role"
  pattern_name = "decoupled-docrepo"
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["events:PutEvents"]
        Resource = ["*"]
      },
      {
        Effect   = "Allow"
        Action   = ["comprehend:DetectSentiment", "comprehend:DetectEntities", "comprehend:DetectKeyPhrases", "comprehend:BatchDetectEntities"]
        Resource = ["*"]
      }
    ]
  })
}

module "decoupled_analyzer_image_role" {
  source              = "./modules/iam"
  role_name           = "${var.project_prefix}-decoupled-analyze-img-role"
  pattern_name        = "decoupled-docrepo"
  managed_policy_arns = [aws_iam_policy.decoupled_s3_read.arn]
  inline_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["events:PutEvents"]
        Resource = ["*"]
      },
      {
        Effect   = "Allow"
        Action   = ["rekognition:DetectLabels"]
        Resource = ["*"]
      }
    ]
  })
}

module "decoupled_analyze_text" {
  source        = "./modules/lambda"
  function_name = "${var.project_prefix}-decoupled-analyze-text"
  description   = "Analyzes text via Comprehend"
  role_arn      = module.decoupled_analyzer_text_role.role_arn
  timeout       = 15
  memory_size   = 512
  source_dir    = "${path.module}/../decoupled-docrepo/analyzers/analyzeText"
  pattern_name  = "decoupled-docrepo"
  environment_variables = {
    language = "en"
  }
}

module "decoupled_analyze_image" {
  source        = "./modules/lambda"
  function_name = "${var.project_prefix}-decoupled-analyze-img"
  description   = "Analyzes images via Rekognition"
  role_arn      = module.decoupled_analyzer_image_role.role_arn
  timeout       = 15
  memory_size   = 512
  source_dir    = "${path.module}/../decoupled-docrepo/analyzers/analyzeImage"
  pattern_name  = "decoupled-docrepo"
  environment_variables = {
    MaxLabels     = "5"
    MinConfidence = "70"
  }
}

module "decoupled_text_event_rule" {
  source       = "./modules/eventbridge"
  rule_name    = "${var.project_prefix}-decoupled-text-rule"
  description  = "Routes text analysis events"
  pattern_name = "decoupled-docrepo"
  event_pattern = jsonencode({
    source      = ["docRepo.converters"]
    detail-type = ["NewTextBatch"]
  })
  target_arns = [module.decoupled_analyze_text.function_arn]
}

module "decoupled_image_event_rule" {
  source       = "./modules/eventbridge"
  rule_name    = "${var.project_prefix}-decoupled-image-rule"
  description  = "Routes image analysis events"
  pattern_name = "decoupled-docrepo"
  event_pattern = jsonencode({
    source      = ["docRepo.s3"]
    detail-type = ["PutObject"]
    detail      = { type = ["jpg", "jpeg"] }
  })
  target_arns = [module.decoupled_analyze_image.function_arn]
}

resource "aws_lambda_permission" "decoupled_text_eb" {
  statement_id  = "AllowDecoupledTextEB"
  action        = "lambda:InvokeFunction"
  function_name = module.decoupled_analyze_text.function_name
  principal     = "events.amazonaws.com"
  source_arn    = module.decoupled_text_event_rule.rule_arn
}

resource "aws_lambda_permission" "decoupled_image_eb" {
  statement_id  = "AllowDecoupledImageEB"
  action        = "lambda:InvokeFunction"
  function_name = module.decoupled_analyze_image.function_name
  principal     = "events.amazonaws.com"
  source_arn    = module.decoupled_image_event_rule.rule_arn
}

# Loader function (Elasticsearch)
module "decoupled_loader_role" {
  source       = "./modules/iam"
  role_name    = "${var.project_prefix}-decoupled-loader-role"
  pattern_name = "decoupled-docrepo"
}

module "decoupled_loader_function" {
  source        = "./modules/lambda"
  function_name = "${var.project_prefix}-decoupled-loader"
  description   = "Loads analyzed data into Elasticsearch"
  role_arn      = module.decoupled_loader_role.role_arn
  timeout       = 5
  memory_size   = 128
  source_dir    = "${path.module}/../decoupled-docrepo/loaders/loadToES"
  pattern_name  = "decoupled-docrepo"
  environment_variables = {
    domain = var.elasticsearch_domain
  }
}

module "decoupled_loader_event_rule" {
  source       = "./modules/eventbridge"
  rule_name    = "${var.project_prefix}-decoupled-loader-rule"
  description  = "Routes analyzer output to ES loader"
  pattern_name = "decoupled-docrepo"
  event_pattern = jsonencode({
    source = ["docRepo.analyzers"]
  })
  target_arns = [module.decoupled_loader_function.function_arn]
}

resource "aws_lambda_permission" "decoupled_loader_eb" {
  statement_id  = "AllowDecoupledLoaderEB"
  action        = "lambda:InvokeFunction"
  function_name = module.decoupled_loader_function.function_name
  principal     = "events.amazonaws.com"
  source_arn    = module.decoupled_loader_event_rule.rule_arn
}
