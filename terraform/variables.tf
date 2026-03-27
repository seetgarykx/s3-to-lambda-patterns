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

# --- Doc Repository Variables ---
variable "es_domain_endpoint" {
  description = "Elasticsearch domain endpoint for doc repository"
  type        = string
  default     = ""
}

# --- Resize Video Variables ---
variable "ffmpeg_layer_arn" {
  description = "ARN of the FFmpeg Lambda Layer"
  type        = string
  default     = ""
}

# --- Translation Variables ---
variable "translation_target_language" {
  description = "Space-separated list of target language codes"
  type        = string
  default     = "fr es it"
}
