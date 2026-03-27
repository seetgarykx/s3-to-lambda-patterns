###############################################################################
# Terraform Outputs
# Key resource identifiers for all migrated patterns
###############################################################################

# ---------- Region Compliance ----------
output "deployed_region" {
  description = "Deployed AWS region (must be ap-southeast-1)"
  value       = data.aws_region.current.name
}

output "account_id" {
  description = "AWS Account ID"
  value       = data.aws_caller_identity.current.account_id
}

# ---------- DDB Importer v1 ----------
output "ddb_importer_v1_bucket" {
  description = "DDB Importer v1 S3 bucket"
  value       = module.ddb_importer_v1_bucket.bucket_id
}

output "ddb_importer_v1_table" {
  description = "DDB Importer v1 DynamoDB table"
  value       = module.ddb_importer_v1_table.table_name
}

output "ddb_import_function_v1" {
  description = "DDB Importer v1 Lambda function"
  value       = module.ddb_import_function_v1.function_name
}

# ---------- DDB Importer v2 ----------
output "ddb_importer_v2_bucket" {
  description = "DDB Importer v2 S3 bucket"
  value       = module.ddb_importer_v2_bucket.bucket_id
}

output "ddb_importer_v2_queue" {
  description = "DDB Importer v2 SQS queue"
  value       = module.ddb_importer_v2_queue.queue_name
}

# ---------- EventBridge ----------
output "eb1_source_bucket" {
  description = "EventBridge pattern 1 source bucket"
  value       = module.eb1_source_bucket.bucket_id
}

output "eb4_buckets" {
  description = "EventBridge pattern 4 multi-bucket names"
  value = [
    module.eb4_bucket_1.bucket_id,
    module.eb4_bucket_2.bucket_id,
    module.eb4_bucket_3.bucket_id
  ]
}

# ---------- Document Repository ----------
output "docrepo_documents_bucket" {
  description = "Document repository documents bucket"
  value       = module.docrepo_documents_bucket.bucket_id
}

output "docrepo_staging_bucket" {
  description = "Document repository staging bucket"
  value       = module.docrepo_staging_bucket.bucket_id
}

output "docrepo_queued_bucket" {
  description = "Document repository queued bucket"
  value       = module.docrepo_queued_bucket.bucket_id
}

# ---------- Video Resize ----------
output "video_source_bucket" {
  description = "Video resize source bucket"
  value       = module.video_source_bucket.bucket_id
}

output "video_output_bucket" {
  description = "Video resize output bucket"
  value       = module.video_output_bucket.bucket_id
}

# ---------- Transcription ----------
output "transcription_bucket" {
  description = "Transcription input bucket"
  value       = module.transcription_bucket.bucket_id
}

# ---------- Translation v1 ----------
output "translation_v1_bucket" {
  description = "Translation v1 bucket"
  value       = module.translation_v1_bucket.bucket_id
}

# ---------- Translation v2 ----------
output "translation_v2_bucket" {
  description = "Translation v2 bucket"
  value       = module.translation_v2_bucket.bucket_id
}

output "translation_v2_results_bucket" {
  description = "Translation v2 results bucket"
  value       = module.results_v2_bucket.bucket_id
}

# ---------- Workflow ----------
output "workflow_bucket" {
  description = "Workflow input bucket"
  value       = module.workflow_bucket.bucket_id
}

output "workflow_state_machine" {
  description = "Workflow Step Functions state machine ARN"
  value       = module.workflow_state_machine.state_machine_arn
}

# ---------- Decoupled Doc Repo ----------
output "decoupled_dept_buckets" {
  description = "Decoupled doc repo department buckets"
  value = [
    module.decoupled_dept1_bucket.bucket_id,
    module.decoupled_dept2_bucket.bucket_id,
    module.decoupled_dept3_bucket.bucket_id
  ]
}
