# =============================================================================
# Root Outputs – S3-to-Lambda Patterns Terraform Migration
# =============================================================================

# --- DDB Importer ---
output "ddb_importer_v1_bucket" {
  description = "DDB Importer v1 S3 bucket name"
  value       = module.ddb_importer_v1_bucket.bucket_name
}

output "ddb_importer_v1_table" {
  description = "DDB Importer v1 DynamoDB table name"
  value       = module.ddb_importer_v1_table.table_name
}

output "ddb_importer_v2_bucket" {
  description = "DDB Importer v2 S3 bucket name"
  value       = module.ddb_importer_v2_bucket.bucket_name
}

output "ddb_importer_v2_table" {
  description = "DDB Importer v2 DynamoDB table name"
  value       = module.ddb_importer_v2_table.table_name
}

# --- EventBridge ---
output "eb1_source_bucket" {
  description = "EventBridge pattern 1 source bucket"
  value       = module.eb1_source_bucket.bucket_name
}

output "eb3_buckets" {
  description = "EventBridge pattern 3 multi-bucket names"
  value = [
    module.eb3_bucket_1.bucket_name,
    module.eb3_bucket_2.bucket_name,
    module.eb3_bucket_3.bucket_name,
  ]
}

output "eb4_buckets" {
  description = "EventBridge pattern 4 N:M bucket names"
  value = [
    module.eb4_bucket_1.bucket_name,
    module.eb4_bucket_2.bucket_name,
    module.eb4_bucket_3.bucket_name,
  ]
}

# --- Doc Repository ---
output "docrepo_documents_bucket" {
  description = "Doc repository documents bucket"
  value       = module.docrepo_documents_bucket.bucket_name
}

output "docrepo_staging_bucket" {
  description = "Doc repository staging bucket"
  value       = module.docrepo_staging_bucket.bucket_name
}

output "docrepo_queued_bucket" {
  description = "Doc repository queued bucket"
  value       = module.docrepo_queued_bucket.bucket_name
}

output "docrepo_api_endpoint" {
  description = "Doc repository HTTP API endpoint"
  value       = aws_apigatewayv2_api.docrepo_api.api_endpoint
}

# --- Resize Video ---
output "video_source_bucket" {
  description = "Video resize source bucket"
  value       = module.video_source_bucket.bucket_name
}

output "video_output_bucket" {
  description = "Video resize output bucket"
  value       = module.video_output_bucket.bucket_name
}

# --- Transcription ---
output "transcription_bucket" {
  description = "Transcription input bucket"
  value       = module.transcription_bucket.bucket_name
}

output "transcription_results_table" {
  description = "Transcription results DynamoDB table"
  value       = module.transcription_results_table.table_name
}

# --- Translation ---
output "translation_v1_bucket" {
  description = "Translation v1 bucket"
  value       = module.translation_v1_bucket.bucket_name
}

output "translation_v2_bucket" {
  description = "Translation v2 bucket"
  value       = module.translation_v2_bucket.bucket_name
}

output "translation_v2_results_bucket" {
  description = "Translation v2 results bucket"
  value       = module.translation_v2_results_bucket.bucket_name
}

# --- Workflow ---
output "workflow_bucket" {
  description = "Workflow input bucket"
  value       = module.workflow_bucket.bucket_name
}

output "state_machine_arn" {
  description = "Step Functions state machine ARN"
  value       = aws_sfn_state_machine.matcher.arn
}

# --- Compliance ---
output "region" {
  description = "Deployment region (must be ap-southeast-1)"
  value       = data.aws_region.current.name
}

output "account_id" {
  description = "AWS Account ID"
  value       = data.aws_caller_identity.current.account_id
}
