###############################################################################
# CloudTrail Module
# Creates CloudTrail trails for S3 data event monitoring
###############################################################################

resource "aws_cloudtrail" "this" {
  name                          = var.trail_name
  s3_bucket_name                = var.logging_bucket_id
  enable_logging                = true
  is_multi_region_trail         = false
  include_global_service_events = false

  event_selector {
    include_management_events = false
    read_write_type           = "All"

    dynamic "data_resource" {
      for_each = [1]
      content {
        type   = "AWS::S3::Object"
        values = var.monitored_s3_arns
      }
    }
  }

  tags = {
    Name          = var.trail_name
    Pattern       = var.pattern_name
    DataResidency = "singapore"
  }
}
