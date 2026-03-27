###############################################################################
# Step Functions Module
# Creates Step Functions state machines for Singapore residency
###############################################################################

resource "aws_sfn_state_machine" "this" {
  name     = var.state_machine_name
  role_arn = var.role_arn != null ? var.role_arn : aws_iam_role.sfn_role.arn

  definition = var.definition

  tags = {
    Name          = var.state_machine_name
    Pattern       = var.pattern_name
    DataResidency = "singapore"
  }
}

# IAM role for Step Functions
resource "aws_iam_role" "sfn_role" {
  name = "${var.state_machine_name}-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "states.ap-southeast-1.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name          = "${var.state_machine_name}-role"
    DataResidency = "singapore"
  }
}

resource "aws_iam_role_policy" "sfn_lambda_invoke" {
  name = "${var.state_machine_name}-lambda-invoke"
  role = aws_iam_role.sfn_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "lambda:InvokeFunction"
        Resource = var.lambda_arns
      }
    ]
  })
}
