variable "role_name" {
  description = "Name of the IAM role"
  type        = string
}

variable "custom_policy_json" {
  description = "Custom IAM policy document JSON"
  type        = string
  default     = ""
}

variable "tags" {
  description = "Additional tags"
  type        = map(string)
  default     = {}
}
