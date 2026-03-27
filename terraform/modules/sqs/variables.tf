variable "queue_name" {
  description = "Name of the SQS queue"
  type        = string
}

variable "pattern_name" {
  description = "Name of the pattern this queue belongs to"
  type        = string
  default     = "general"
}

variable "delay_seconds" {
  description = "Delay in seconds before messages become visible"
  type        = number
  default     = 0
}

variable "max_message_size" {
  description = "Maximum message size in bytes"
  type        = number
  default     = 262144
}

variable "message_retention_seconds" {
  description = "Message retention period in seconds"
  type        = number
  default     = 345600
}

variable "receive_wait_time_seconds" {
  description = "Long polling wait time"
  type        = number
  default     = 0
}

variable "visibility_timeout_seconds" {
  description = "Visibility timeout in seconds"
  type        = number
  default     = 30
}

variable "create_dlq" {
  description = "Whether to create a dead-letter queue"
  type        = bool
  default     = true
}
