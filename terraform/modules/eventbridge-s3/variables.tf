variable "logging_bucket_name" {
  description = "Name of the CloudTrail logging bucket"
  type        = string
}

variable "trail_name" {
  description = "Name of the CloudTrail trail"
  type        = string
}

variable "rule_name" {
  description = "Name of the EventBridge rule"
  type        = string
}

variable "monitored_bucket_arns" {
  description = "List of S3 bucket ARN prefixes to monitor (e.g., arn:aws:s3:::bucket/)"
  type        = list(string)
}

variable "monitored_bucket_names" {
  description = "List of bucket names for EventBridge event pattern matching"
  type        = list(string)
}

variable "target_lambda_arns" {
  description = "List of Lambda function ARNs to invoke on events"
  type        = list(string)
}

variable "force_destroy" {
  description = "Allow bucket to be destroyed even if it contains objects"
  type        = bool
  default     = false
}

variable "tags" {
  description = "Additional tags"
  type        = map(string)
  default     = {}
}
