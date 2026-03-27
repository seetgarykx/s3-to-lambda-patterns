output "trail_arn" {
  description = "ARN of the CloudTrail trail"
  value       = aws_cloudtrail.this.arn
}

output "logging_bucket_arn" {
  description = "ARN of the logging bucket"
  value       = aws_s3_bucket.logging.arn
}

output "event_rule_arn" {
  description = "ARN of the EventBridge rule"
  value       = aws_cloudwatch_event_rule.s3_put.arn
}
