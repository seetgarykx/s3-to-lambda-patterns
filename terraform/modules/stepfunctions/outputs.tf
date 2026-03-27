output "state_machine_arn" {
  description = "The ARN of the state machine"
  value       = aws_sfn_state_machine.this.arn
}

output "role_arn" {
  description = "The ARN of the Step Functions execution role"
  value       = aws_iam_role.sfn_role.arn
}
