###############################################################################
# Global Variables
# All defaults enforce Singapore (ap-southeast-1) residency
###############################################################################

variable "aws_region" {
  description = "AWS region - locked to Singapore for data residency compliance"
  type        = string
  default     = "ap-southeast-1"

  validation {
    condition     = var.aws_region == "ap-southeast-1"
    error_message = "Region MUST be ap-southeast-1 (Singapore) to satisfy data residency requirements."
  }
}

variable "project_prefix" {
  description = "Prefix for all resource names"
  type        = string
  default     = "s3-lambda-patterns"
}

variable "environment" {
  description = "Deployment environment"
  type        = string
  default     = "production"

  validation {
    condition     = contains(["production", "staging", "development"], var.environment)
    error_message = "Environment must be one of: production, staging, development."
  }
}

# ---------- DDB Importer v1 ----------
variable "ddb_importer_v1_bucket_name" {
  description = "S3 bucket name for DynamoDB importer v1"
  type        = string
  default     = "patterns-ddb-importer-v1-sg"
}

# ---------- DDB Importer v2 ----------
variable "ddb_importer_v2_bucket_name" {
  description = "S3 bucket name for DynamoDB importer v2"
  type        = string
  default     = "patterns-ddb-importer-v2-sg"
}

# ---------- EventBridge ----------
variable "eventbridge_source_bucket_name" {
  description = "Source bucket for EventBridge integration"
  type        = string
  default     = "patterns-s3-eventbridge-src-sg"
}

variable "eventbridge_logging_bucket_name" {
  description = "CloudTrail logging bucket for EventBridge"
  type        = string
  default     = "patterns-s3-eventbridge-ct-logs-sg"
}

variable "eventbridge_multi_bucket_prefix" {
  description = "Prefix for multi-bucket EventBridge pattern"
  type        = string
  default     = "patterns-s3-eventbridge-multi-sg"
}

# ---------- Document Repository ----------
variable "docrepo_documents_bucket_name" {
  description = "Documents bucket for doc repository"
  type        = string
  default     = "patterns-s3docrepo-documents-sg"
}

variable "docrepo_staging_bucket_name" {
  description = "Staging bucket for doc repository"
  type        = string
  default     = "patterns-s3docrepo-staging-sg"
}

variable "docrepo_queued_bucket_name" {
  description = "Queued bucket for doc repository"
  type        = string
  default     = "patterns-s3docrepo-queued-sg"
}

variable "elasticsearch_domain" {
  description = "Elasticsearch domain endpoint"
  type        = string
  default     = "PLACEHOLDER-ENDPOINT.ap-southeast-1.es.amazonaws.com"
}

# ---------- Resize Video ----------
variable "video_source_bucket_name" {
  description = "Source bucket for video resizer"
  type        = string
  default     = "video-converter-source-sg"
}

variable "video_output_bucket_name" {
  description = "Output bucket for video resizer"
  type        = string
  default     = "video-converter-dest-sg"
}

variable "ffmpeg_layer_arn" {
  description = "ARN for the FFmpeg Lambda Layer"
  type        = string
  default     = ""
}

# ---------- Transcription ----------
variable "transcription_bucket_name" {
  description = "Bucket for audio transcription"
  type        = string
  default     = "patterns-audio-analyzer-sg"
}

# ---------- Translation v1 ----------
variable "translation_v1_bucket_name" {
  description = "Translation bucket for v1"
  type        = string
  default     = "patterns-translation-v1-sg"
}

variable "batching_v1_bucket_name" {
  description = "Batching bucket for translation v1"
  type        = string
  default     = "patterns-batching-v1-sg"
}

variable "target_language" {
  description = "Target translation languages (space-separated codes)"
  type        = string
  default     = "fr es it"
}

# ---------- Translation v2 ----------
variable "translation_v2_bucket_name" {
  description = "Translation bucket for v2"
  type        = string
  default     = "patterns-translation-v2-sg"
}

variable "batching_v2_bucket_name" {
  description = "Batching bucket for translation v2"
  type        = string
  default     = "patterns-batching-v2-sg"
}

variable "results_v2_bucket_name" {
  description = "Results bucket for translation v2"
  type        = string
  default     = "patterns-results-v2-sg"
}

# ---------- Workflow ----------
variable "workflow_bucket_name" {
  description = "Input bucket for Step Functions workflow"
  type        = string
  default     = "patterns-s3workflow-sg"
}

# ---------- Decoupled Doc Repo ----------
variable "decoupled_dept1_bucket_name" {
  description = "Department 1 documents bucket"
  type        = string
  default     = "patterns-s3-eventbridge-docs1-sg"
}

variable "decoupled_dept2_bucket_name" {
  description = "Department 2 documents bucket"
  type        = string
  default     = "patterns-s3-eventbridge-docs2-sg"
}

variable "decoupled_dept3_bucket_name" {
  description = "Department 3 documents bucket"
  type        = string
  default     = "patterns-s3-eventbridge-docs3-sg"
}

variable "decoupled_logging_bucket_name" {
  description = "CloudTrail logging bucket for decoupled doc repo"
  type        = string
  default     = "patterns-s3-eventbridge-docs-logs-sg"
}
