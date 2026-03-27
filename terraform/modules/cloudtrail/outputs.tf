output "trail_arn" {
  description = "The ARN of the CloudTrail trail"
  value       = aws_cloudtrail.this.arn
}

output "trail_name" {
  description = "The name of the CloudTrail trail"
  value       = aws_cloudtrail.this.id
}
