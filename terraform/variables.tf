# =============================================================================
# Root Variables – S3-to-Lambda Patterns Terraform Migration
# =============================================================================

variable "environment" {
  description = "Deployment environment (dev, staging, prod)"
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be one of: dev, staging, prod."
  }
}

variable "project_prefix" {
  description = "Prefix for all resource names to ensure uniqueness"
  type        = string
  default     = "s3lambda"

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.project_prefix))
    error_message = "Project prefix must contain only lowercase letters, numbers, and hyphens."
  }
}

variable "aws_region" {
  description = "AWS region – hardcoded to ap-southeast-1 for Singapore residency"
  type        = string
  default     = "ap-southeast-1"

  validation {
    condition     = var.aws_region == "ap-southeast-1"
    error_message = "Region MUST be ap-southeast-1 (Singapore) per compliance policy."
  }
}

variable "lambda_runtime" {
  description = "Node.js runtime for Lambda functions"
  type        = string
  default     = "nodejs18.x"
}

# --- DDB Importer Variables ---
variable "ddb_importer_v1_bucket_name" {
  description = "Bucket name for DynamoDB Importer v1"
  type        = string
  default     = "patterns-ddb-importer-v1"
}

variable "ddb_importer_v2_bucket_name" {
  description = "Bucket name for DynamoDB Importer v2"
  type        = string
  default     = "patterns-ddb-importer-v2"
}

# --- EventBridge Variables ---
variable "eventbridge_source_bucket_name" {
  description = "Source bucket for EventBridge integration"
  type        = string
  default     = "patterns-s3-eventbridge-src-bucket"
}

variable "eventbridge_logging_bucket_name" {
  description = "CloudTrail logging bucket for EventBridge"
  type        = string
  default     = "patterns-s3-eventbridge-ct-logs"
}

# --- Doc Repository Variables ---
variable "docrepo_documents_bucket" {
  description = "Documents bucket for doc repository pattern"
  type        = string
  default     = "patterns-s3docrepo-documents"
}

variable "docrepo_staging_bucket" {
  description = "Staging bucket for doc repository pattern"
  type        = string
  default     = "patterns-s3docrepo-staging"
}

variable "docrepo_queued_bucket" {
  description = "Queued bucket for doc repository pattern"
  type        = string
  default     = "patterns-s3docrepo-queued"
}

variable "es_domain_endpoint" {
  description = "Elasticsearch domain endpoint for doc repository"
  type        = string
  default     = ""
}

# --- Resize Video Variables ---
variable "video_source_bucket" {
  description = "Source bucket for video resize pattern"
  type        = string
  default     = "video-converter-example-source"
}

variable "video_output_bucket" {
  description = "Output bucket for video resize pattern"
  type        = string
  default     = "video-converter-example-dest"
}

variable "ffmpeg_layer_arn" {
  description = "ARN of the FFmpeg Lambda Layer"
  type        = string
  default     = ""
}

# --- Transcription Variables ---
variable "transcription_bucket_name" {
  description = "Input bucket for transcription pattern"
  type        = string
  default     = "patterns-audio-analyzer"
}

# --- Translation Variables ---
variable "translation_target_language" {
  description = "Space-separated list of target language codes"
  type        = string
  default     = "fr es it"
}

variable "translation_v1_bucket" {
  description = "Translation bucket for v1"
  type        = string
  default     = "patterns-translation-v1"
}

variable "translation_v1_batching_bucket" {
  description = "Batching bucket for translation v1"
  type        = string
  default     = "patterns-batching-v1"
}

variable "translation_v2_bucket" {
  description = "Translation bucket for v2"
  type        = string
  default     = "patterns-translation-v2"
}

variable "translation_v2_batching_bucket" {
  description = "Batching bucket for translation v2"
  type        = string
  default     = "patterns-batching-v2"
}

variable "translation_v2_results_bucket" {
  description = "Results bucket for translation v2"
  type        = string
  default     = "patterns-results-v2"
}

# --- Workflow Variables ---
variable "workflow_bucket_name" {
  description = "Input bucket for Step Functions workflow pattern"
  type        = string
  default     = "patterns-s3workflow"
}
