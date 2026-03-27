variable "trail_name" {
  description = "Name of the CloudTrail trail"
  type        = string
}

variable "logging_bucket_id" {
  description = "S3 bucket ID for CloudTrail logs"
  type        = string
}

variable "monitored_s3_arns" {
  description = "List of S3 bucket ARNs to monitor (with trailing /)"
  type        = list(string)
}

variable "pattern_name" {
  description = "Name of the pattern this trail belongs to"
  type        = string
  default     = "general"
}
