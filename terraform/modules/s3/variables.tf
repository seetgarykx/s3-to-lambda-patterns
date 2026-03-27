variable "bucket_name" {
  description = "Name of the S3 bucket"
  type        = string
}

variable "pattern_name" {
  description = "Name of the pattern this bucket belongs to"
  type        = string
  default     = "general"
}

variable "force_destroy" {
  description = "Allow bucket to be destroyed even if not empty"
  type        = bool
  default     = false
}

variable "versioning_enabled" {
  description = "Enable versioning on the bucket"
  type        = bool
  default     = true
}

variable "lambda_notifications" {
  description = "List of Lambda notification configurations"
  type = list(object({
    lambda_arn    = string
    events        = list(string)
    filter_prefix = optional(string)
    filter_suffix = optional(string)
  }))
  default = []
}
