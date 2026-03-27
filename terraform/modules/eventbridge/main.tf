###############################################################################
# EventBridge Module
# Creates EventBridge rules for S3-to-Lambda event routing
###############################################################################

resource "aws_cloudwatch_event_rule" "this" {
  name          = var.rule_name
  description   = var.description
  state         = "ENABLED"
  event_pattern = var.event_pattern

  tags = {
    Name          = var.rule_name
    Pattern       = var.pattern_name
    DataResidency = "singapore"
  }
}

resource "aws_cloudwatch_event_target" "targets" {
  count = length(var.target_arns)
  rule  = aws_cloudwatch_event_rule.this.name
  arn   = var.target_arns[count.index]

  target_id = "${var.rule_name}-target-${count.index}"
}
