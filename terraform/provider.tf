# =============================================================================
# Accenture Cloud Migration – S3-to-Lambda Patterns
# Lead Cloud Architect: Terraform Provider Configuration
# Region Lock: ap-southeast-1 (Singapore) – MAS TRM Compliance
# =============================================================================

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
  }
}

# -----------------------------------------------------------------------------
# PRIMARY PROVIDER – Singapore (ap-southeast-1) ONLY
# All resources are pinned to this region for MAS/PDPA data-residency compliance.
# -----------------------------------------------------------------------------
provider "aws" {
  region = "ap-southeast-1"

  default_tags {
    tags = {
      Project     = "s3-to-lambda-patterns"
      ManagedBy   = "terraform"
      Environment = var.environment
      Compliance  = "MAS-TRM-PDPA-SG"
      DataRegion  = "ap-southeast-1"
    }
  }
}
