# ---------------------------------------------------------------------------
# SCANNER LAMBDA ROLE - read-only on AWS resources, write-only to findings table
# ---------------------------------------------------------------------------
resource "aws_iam_role" "scanner_lambda_role" {
  name = "${var.project_name}-scanner-lambda-role"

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
}

resource "aws_iam_role_policy" "scanner_lambda_policy" {
  name = "${var.project_name}-scanner-lambda-policy"
  role = aws_iam_role.scanner_lambda_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReadOnlyResourceAccess"
        Effect = "Allow"
        Action = [
          "ec2:DescribeInstances",
          "ec2:DescribeVolumes",
          "ec2:DescribeAddresses",
          "ec2:DescribeSnapshots",
          "cloudwatch:GetMetricStatistics",
          "cloudwatch:GetMetricData",
          "cloudwatch:PutMetricData",
          "ce:GetCostAndUsage"
        ]
        Resource = "*"
      },
      {
        Sid    = "DynamoDBWriteAccess"
        Effect = "Allow"
        Action = [
          "dynamodb:PutItem",
          "dynamodb:Query",
          "dynamodb:Scan"
        ]
        Resource = aws_dynamodb_table.cost_findings.arn
      },
      {
        Sid    = "LambdaLogging"
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "arn:aws:logs:*:*:*"
      }
    ]
  })
}

# ---------------------------------------------------------------------------
# NOTIFIER LAMBDA ROLE - read-only on findings table, no write access at all
# ---------------------------------------------------------------------------
resource "aws_iam_role" "notifier_lambda_role" {
  name = "${var.project_name}-notifier-lambda-role"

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
}

resource "aws_iam_role_policy" "notifier_lambda_policy" {
  name = "${var.project_name}-notifier-lambda-policy"
  role = aws_iam_role.notifier_lambda_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "DynamoDBReadAccess"
        Effect = "Allow"
        Action = [
          "dynamodb:Scan",
          "dynamodb:Query"
        ]
        Resource = aws_dynamodb_table.cost_findings.arn
      },
      {
        Sid    = "LambdaLogging"
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "arn:aws:logs:*:*:*"
      }
    ]
  })
}

# ---------------------------------------------------------------------------
# REMEDIATOR LAMBDA ROLE - the key safety guardrail:
# StopInstances / DeleteVolume / ReleaseAddress ONLY allowed on resources
# explicitly tagged AutoManaged = true (enforced by AWS, not just our code)
# ---------------------------------------------------------------------------
resource "aws_iam_role" "remediator_lambda_role" {
  name = "${var.project_name}-remediator-lambda-role"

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
}

resource "aws_iam_role_policy" "remediator_lambda_policy" {
  name = "${var.project_name}-remediator-lambda-policy"
  role = aws_iam_role.remediator_lambda_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "DescribeTagsAccess"
        Effect = "Allow"
        Action = [
          "ec2:DescribeTags",
          "ec2:DescribeInstances",
          "ec2:DescribeVolumes",
          "ec2:DescribeAddresses"
        ]
        Resource = "*"
      },
      {
        Sid    = "TaggedRemediationOnly"
        Effect = "Allow"
        Action = [
          "ec2:StopInstances",
          "ec2:DeleteVolume",
          "ec2:ReleaseAddress"
        ]
        Resource = "*"
        Condition = {
          StringEquals = {
            "aws:ResourceTag/AutoManaged" = "true"
          }
        }
      },
      {
        Sid    = "LambdaLogging"
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "arn:aws:logs:*:*:*"
      }
    ]
  })
}
