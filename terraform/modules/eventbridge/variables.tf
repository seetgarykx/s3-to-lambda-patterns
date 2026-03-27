variable "rule_name" {
  description = "Name of the EventBridge rule"
  type        = string
}

variable "description" {
  description = "Description of the EventBridge rule"
  type        = string
  default     = ""
}

variable "event_pattern" {
  description = "JSON event pattern for the rule"
  type        = string
}

variable "target_arns" {
  description = "List of target ARNs (Lambda function ARNs)"
  type        = list(string)
}

variable "pattern_name" {
  description = "Name of the pattern this rule belongs to"
  type        = string
  default     = "general"
}
