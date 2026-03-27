variable "role_name" {
  description = "Name of the IAM role"
  type        = string
}

variable "pattern_name" {
  description = "Name of the pattern this role belongs to"
  type        = string
  default     = "general"
}

variable "managed_policy_arns" {
  description = "List of managed IAM policy ARNs to attach"
  type        = list(string)
  default     = []
}

variable "inline_policy_json" {
  description = "JSON string for an inline IAM policy"
  type        = string
  default     = null
}
