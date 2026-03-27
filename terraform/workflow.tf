# =============================================================================
# Pattern: Step Functions Workflow
# Migrated from: workflow/template.yaml
#
# Flow: S3 (any upload) → Lambda (StartExecution) → Step Functions
#       → Lambda (Decider/Rekognition) → Choice
#       → Lambda (Match) or Lambda (NoMatch)
#
# Compliance: AES-256, Singapore region lock, least-privilege IAM.
# =============================================================================

module "workflow_bucket" {
  source      = "./modules/s3-notification-lambda"
  bucket_name = "${var.project_prefix}-${var.environment}-workflow"
  lambda_notifications = [
    {
      lambda_arn = aws_lambda_function.workflow_start_execution.arn
      events     = ["s3:ObjectCreated:*"]
    }
  ]
  tags = { Pattern = "workflow" }

  depends_on = [aws_lambda_permission.workflow_start_s3]
}

# --- IAM Roles ---
module "workflow_start_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-wf-start-role"
  custom_policy_json = data.aws_iam_policy_document.workflow_start_policy.json
  tags               = { Pattern = "workflow" }
}

module "workflow_decider_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-wf-decider-role"
  custom_policy_json = data.aws_iam_policy_document.workflow_decider_policy.json
  tags               = { Pattern = "workflow" }
}

module "workflow_match_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-wf-match-role"
  custom_policy_json = ""
  tags               = { Pattern = "workflow" }
}

module "workflow_nomatch_role" {
  source             = "./modules/iam"
  role_name          = "${var.project_prefix}-${var.environment}-wf-nomatch-role"
  custom_policy_json = ""
  tags               = { Pattern = "workflow" }
}

data "aws_iam_policy_document" "workflow_start_policy" {
  statement {
    sid    = "S3Access"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:ListBucket",
    ]
    resources = [
      module.workflow_bucket.bucket_arn,
      "${module.workflow_bucket.bucket_arn}/*",
    ]
  }
  statement {
    sid    = "StepFunctionsAccess"
    effect = "Allow"
    actions = [
      "states:StartExecution",
    ]
    resources = [aws_sfn_state_machine.matcher.arn]
  }
}

data "aws_iam_policy_document" "workflow_decider_policy" {
  statement {
    sid    = "S3ReadAccess"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:ListBucket",
    ]
    resources = [
      module.workflow_bucket.bucket_arn,
      "${module.workflow_bucket.bucket_arn}/*",
    ]
  }
  statement {
    sid    = "RekognitionAccess"
    effect = "Allow"
    actions = [
      "rekognition:DetectLabels",
    ]
    resources = ["*"]
  }
}

# --- Lambda Functions ---
resource "aws_lambda_function" "workflow_start_execution" {
  function_name = "${var.project_prefix}-${var.environment}-wf-start"
  role          = module.workflow_start_role.role_arn
  handler       = "app.handler"
  runtime       = var.lambda_runtime
  timeout       = 15
  memory_size   = 128

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  environment {
    variables = {
      stateMachineArn = aws_sfn_state_machine.matcher.arn
    }
  }

  tags = {
    Pattern    = "workflow"
    SourcePath = "workflow/StartExecutionFunction"
  }
}

resource "aws_lambda_function" "workflow_decider" {
  function_name = "${var.project_prefix}-${var.environment}-wf-decider"
  role          = module.workflow_decider_role.role_arn
  handler       = "app.handler"
  runtime       = var.lambda_runtime
  timeout       = 15
  memory_size   = 128

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  environment {
    variables = {
      requiredLabels = "Cat Mammal"
      minConfidence  = "70"
    }
  }

  tags = {
    Pattern    = "workflow"
    SourcePath = "workflow/deciderFunction"
  }
}

resource "aws_lambda_function" "workflow_match" {
  function_name = "${var.project_prefix}-${var.environment}-wf-match"
  role          = module.workflow_match_role.role_arn
  handler       = "match.handler"
  runtime       = var.lambda_runtime
  timeout       = 15
  memory_size   = 128

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  tags = {
    Pattern    = "workflow"
    SourcePath = "workflow/resultFunction"
  }
}

resource "aws_lambda_function" "workflow_nomatch" {
  function_name = "${var.project_prefix}-${var.environment}-wf-nomatch"
  role          = module.workflow_nomatch_role.role_arn
  handler       = "noMatch.handler"
  runtime       = var.lambda_runtime
  timeout       = 15
  memory_size   = 128

  filename         = data.archive_file.lambda_placeholder.output_path
  source_code_hash = data.archive_file.lambda_placeholder.output_base64sha256

  tags = {
    Pattern    = "workflow"
    SourcePath = "workflow/resultFunction"
  }
}

# --- Lambda Permission ---
resource "aws_lambda_permission" "workflow_start_s3" {
  statement_id  = "AllowS3Invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.workflow_start_execution.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = "arn:aws:s3:::${var.project_prefix}-${var.environment}-workflow"
}

# --- Step Functions State Machine ---
resource "aws_iam_role" "sfn_role" {
  name = "${var.project_prefix}-${var.environment}-sfn-matcher-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "states.ap-southeast-1.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = { Pattern = "workflow" }
}

resource "aws_iam_role_policy" "sfn_lambda_invoke" {
  name = "${var.project_prefix}-${var.environment}-sfn-lambda-invoke"
  role = aws_iam_role.sfn_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = "lambda:InvokeFunction"
        Resource = [
          aws_lambda_function.workflow_decider.arn,
          aws_lambda_function.workflow_match.arn,
          aws_lambda_function.workflow_nomatch.arn,
        ]
      }
    ]
  })
}

resource "aws_sfn_state_machine" "matcher" {
  name     = "${var.project_prefix}-${var.environment}-matcher"
  role_arn = aws_iam_role.sfn_role.arn

  definition = jsonencode({
    Comment = "Does this match or not?"
    StartAt = "Decider"
    States = {
      Decider = {
        Type     = "Task"
        Resource = aws_lambda_function.workflow_decider.arn
        Next     = "ChoiceState"
      }
      ChoiceState = {
        Type = "Choice"
        Choices = [
          {
            Variable     = "$"
            StringEquals = "Match"
            Next         = "MatchFound"
          },
          {
            Variable     = "$"
            StringEquals = "NoMatch"
            Next         = "NoMatchFound"
          }
        ]
        Default = "Unknown"
      }
      MatchFound = {
        Type     = "Task"
        Resource = aws_lambda_function.workflow_match.arn
        Next     = "NextState"
      }
      NoMatchFound = {
        Type     = "Task"
        Resource = aws_lambda_function.workflow_nomatch.arn
        Next     = "NextState"
      }
      Unknown = {
        Type  = "Fail"
        Error = "DefaultStateError"
        Cause = "Failed test!"
      }
      NextState = {
        Type = "Pass"
        End  = true
      }
    }
  })

  tags = { Pattern = "workflow" }
}
