###############################################################################
# IAM Module
# Creates IAM roles and policies for Lambda functions
###############################################################################

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# Lambda execution role
resource "aws_iam_role" "lambda_role" {
  name = var.role_name

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name          = var.role_name
    Pattern       = var.pattern_name
    DataResidency = "singapore"
  }
}

# Basic Lambda execution policy (CloudWatch Logs)
resource "aws_iam_role_policy_attachment" "lambda_basic" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# Attach additional managed policies
resource "aws_iam_role_policy_attachment" "additional_policies" {
  count      = length(var.managed_policy_arns)
  role       = aws_iam_role.lambda_role.name
  policy_arn = var.managed_policy_arns[count.index]
}

# Inline policy for custom permissions
resource "aws_iam_role_policy" "inline_policy" {
  count = var.inline_policy_json != null ? 1 : 0
  name  = "${var.role_name}-inline"
  role  = aws_iam_role.lambda_role.id

  policy = var.inline_policy_json
}
