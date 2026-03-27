# =============================================================================
# Module: dynamodb
# Creates a DynamoDB table with encryption at rest.
# =============================================================================

resource "aws_dynamodb_table" "this" {
  name         = var.table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = var.hash_key

  attribute {
    name = var.hash_key
    type = var.hash_key_type
  }

  dynamic "attribute" {
    for_each = var.range_key != "" ? [1] : []
    content {
      name = var.range_key
      type = var.range_key_type
    }
  }

  dynamic "global_secondary_index" {
    for_each = var.range_key != "" ? [] : []
    content {
      name            = ""
      hash_key        = ""
      projection_type = "ALL"
    }
  }

  server_side_encryption {
    enabled = true
  }

  point_in_time_recovery {
    enabled = true
  }

  tags = merge(var.tags, {
    Module     = "dynamodb"
    Encryption = "AWS-managed-CMK"
  })

  lifecycle {
    ignore_changes = [
      read_capacity,
      write_capacity,
    ]
  }
}
