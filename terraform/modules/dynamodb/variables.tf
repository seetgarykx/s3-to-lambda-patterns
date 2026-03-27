variable "table_name" {
  description = "Name of the DynamoDB table"
  type        = string
}

variable "hash_key" {
  description = "Hash key attribute name"
  type        = string
}

variable "hash_key_type" {
  description = "Hash key attribute type (S, N, B)"
  type        = string
  default     = "S"
}

variable "range_key" {
  description = "Range key attribute name (optional)"
  type        = string
  default     = ""
}

variable "range_key_type" {
  description = "Range key attribute type (S, N, B)"
  type        = string
  default     = "S"
}

variable "tags" {
  description = "Additional tags"
  type        = map(string)
  default     = {}
}
