# =============================================================================
# Data Sources
# =============================================================================

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# Placeholder Lambda deployment packages.
# In production, replace with actual code artifacts from CI/CD pipeline.
data "archive_file" "lambda_placeholder" {
  type        = "zip"
  output_path = "${path.module}/.build/placeholder.zip"

  source {
    content  = "exports.handler = async (event) => { console.log(JSON.stringify(event)); return { statusCode: 200 }; };"
    filename = "app.js"
  }
}
