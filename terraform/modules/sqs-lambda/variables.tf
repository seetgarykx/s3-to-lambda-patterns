variable "queue_name" {
  description = "Name of the SQS queue"
  type        = string
}

variable "visibility_timeout" {
  description = "Visibility timeout in seconds"
  type        = number
  default     = 60
}

variable "message_retention" {
  description = "Message retention period in seconds"
  type        = number
  default     = 345600
}

variable "consumer_lambda_arn" {
  description = "ARN of the Lambda function that consumes messages"
  type        = string
  default     = ""
}

variable "batch_size" {
  description = "Number of messages to deliver per batch"
  type        = number
  default     = 1
}

variable "tags" {
  description = "Additional tags"
  type        = map(string)
  default     = {}
}
