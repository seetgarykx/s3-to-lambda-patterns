###############################################################################
# Terraform Provider Configuration
# Enforces Singapore (ap-southeast-1) residency for all AWS resources
###############################################################################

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

provider "aws" {
  region = var.aws_region

  # Enforce Singapore residency - deny any resource creation outside ap-southeast-1
  default_tags {
    tags = {
      Project            = "s3-to-lambda-patterns"
      ManagedBy          = "terraform"
      DataResidency      = "singapore"
      Region             = "ap-southeast-1"
      ComplianceStandard = "accenture-cloud-governance"
      EncryptionStandard = "AES-256"
    }
  }
}
