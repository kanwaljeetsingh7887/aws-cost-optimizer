# ---------------------------------------------------------------------------
# SCANNER LAMBDA
# ---------------------------------------------------------------------------
data "archive_file" "scanner_zip" {
  type        = "zip"
  source_file = "${path.module}/../lambda_functions/scanner/lambda_function.py"
  output_path = "${path.module}/../lambda_functions/scanner/scanner.zip"
}

resource "aws_lambda_function" "scanner" {
  function_name = "${var.project_name}-scanner"
  role          = aws_iam_role.scanner_lambda_role.arn
  handler       = "lambda_function.lambda_handler"
  runtime       = "python3.12"
  timeout       = 60
  memory_size   = 256

  filename         = data.archive_file.scanner_zip.output_path
  source_code_hash = data.archive_file.scanner_zip.output_base64sha256

  environment {
    variables = {
      TABLE_NAME = aws_dynamodb_table.cost_findings.name
    }
  }

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

output "scanner_lambda_name" {
  value = aws_lambda_function.scanner.function_name
}

# ---------------------------------------------------------------------------
# NOTIFIER LAMBDA
# ---------------------------------------------------------------------------
data "archive_file" "notifier_zip" {
  type        = "zip"
  source_file = "${path.module}/../lambda_functions/notifier/lambda_function.py"
  output_path = "${path.module}/../lambda_functions/notifier/notifier.zip"
}

resource "aws_lambda_function" "notifier" {
  function_name = "${var.project_name}-notifier"
  role          = aws_iam_role.notifier_lambda_role.arn
  handler       = "lambda_function.lambda_handler"
  runtime       = "python3.12"
  timeout       = 30
  memory_size   = 128

  filename         = data.archive_file.notifier_zip.output_path
  source_code_hash = data.archive_file.notifier_zip.output_base64sha256

  environment {
    variables = {
      TABLE_NAME        = aws_dynamodb_table.cost_findings.name
      SLACK_WEBHOOK_URL  = var.slack_webhook_url
    }
  }

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

output "notifier_lambda_name" {
  value = aws_lambda_function.notifier.function_name
}

# ---------------------------------------------------------------------------
# REMEDIATOR LAMBDA
# ---------------------------------------------------------------------------
data "archive_file" "remediator_zip" {
  type        = "zip"
  source_file = "${path.module}/../lambda_functions/remediator/lambda_function.py"
  output_path = "${path.module}/../lambda_functions/remediator/remediator.zip"
}

resource "aws_lambda_function" "remediator" {
  function_name = "${var.project_name}-remediator"
  role          = aws_iam_role.remediator_lambda_role.arn
  handler       = "lambda_function.lambda_handler"
  runtime       = "python3.12"
  timeout       = 60
  memory_size   = 128

  filename         = data.archive_file.remediator_zip.output_path
  source_code_hash = data.archive_file.remediator_zip.output_base64sha256

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

output "remediator_lambda_name" {
  value = aws_lambda_function.remediator.function_name
}
