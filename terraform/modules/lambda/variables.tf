variable "function_name" {
  description = "Name of the Lambda function"
  type        = string
}

variable "description" {
  description = "Description of the Lambda function"
  type        = string
  default     = ""
}

variable "role_arn" {
  description = "IAM role ARN for the Lambda function"
  type        = string
}

variable "handler" {
  description = "Lambda handler (e.g., app.handler)"
  type        = string
  default     = "app.handler"
}

variable "runtime" {
  description = "Lambda runtime"
  type        = string
  default     = "nodejs18.x"
}

variable "timeout" {
  description = "Function timeout in seconds"
  type        = number
  default     = 15
}

variable "memory_size" {
  description = "Function memory in MB"
  type        = number
  default     = 128
}

variable "source_dir" {
  description = "Path to the Lambda function source code directory"
  type        = string
}

variable "environment_variables" {
  description = "Environment variables for the Lambda function"
  type        = map(string)
  default     = {}
}

variable "layers" {
  description = "List of Lambda Layer ARNs"
  type        = list(string)
  default     = []
}

variable "reserved_concurrent_executions" {
  description = "Reserved concurrent executions (-1 for unreserved)"
  type        = number
  default     = -1
}

variable "ephemeral_storage_size" {
  description = "Ephemeral storage size in MB (512-10240)"
  type        = number
  default     = null
}

variable "pattern_name" {
  description = "Name of the pattern this function belongs to"
  type        = string
  default     = "general"
}

variable "s3_trigger_bucket_arn" {
  description = "S3 bucket ARN that triggers this Lambda (null if not triggered by S3)"
  type        = string
  default     = null
}

variable "eventbridge_rule_arn" {
  description = "EventBridge rule ARN that triggers this Lambda (null if not triggered by EventBridge)"
  type        = string
  default     = null
}

variable "sqs_trigger_arn" {
  description = "SQS queue ARN that triggers this Lambda (null if not triggered by SQS)"
  type        = string
  default     = null
}

variable "sqs_batch_size" {
  description = "SQS event source mapping batch size"
  type        = number
  default     = 1
}
