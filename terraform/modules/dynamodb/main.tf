###############################################################################
# DynamoDB Table Module
# Creates DynamoDB tables with encryption for Singapore residency
###############################################################################

resource "aws_dynamodb_table" "this" {
  name         = var.table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = var.hash_key
  range_key    = var.range_key

  dynamic "attribute" {
    for_each = var.attributes
    content {
      name = attribute.value.name
      type = attribute.value.type
    }
  }

  # AES-256 encryption at rest (default AWS-owned key)
  server_side_encryption {
    enabled = true
  }

  point_in_time_recovery {
    enabled = var.point_in_time_recovery
  }

  tags = {
    Name          = var.table_name
    Pattern       = var.pattern_name
    DataResidency = "singapore"
    Encryption    = "AES-256"
  }
}
