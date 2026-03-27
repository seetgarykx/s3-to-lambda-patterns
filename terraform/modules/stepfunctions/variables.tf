variable "state_machine_name" {
  description = "Name of the Step Functions state machine"
  type        = string
}

variable "role_arn" {
  description = "IAM role ARN for the state machine (uses auto-created role if null)"
  type        = string
  default     = null
}

variable "definition" {
  description = "JSON definition of the state machine"
  type        = string
}

variable "lambda_arns" {
  description = "List of Lambda ARNs the state machine can invoke"
  type        = list(string)
  default     = ["*"]
}

variable "pattern_name" {
  description = "Name of the pattern this state machine belongs to"
  type        = string
  default     = "general"
}
