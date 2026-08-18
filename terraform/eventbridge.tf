resource "aws_cloudwatch_event_rule" "daily_scan" {
  name                = "${var.project_name}-daily-scan"
  description         = "Triggers the cost optimizer Step Functions workflow once a day"
  schedule_expression = "cron(0 8 * * ? *)" # 8 AM UTC daily - adjust as needed

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

resource "aws_iam_role" "eventbridge_sfn_role" {
  name = "${var.project_name}-eventbridge-sfn-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "events.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy" "eventbridge_sfn_policy" {
  name = "${var.project_name}-eventbridge-sfn-policy"
  role = aws_iam_role.eventbridge_sfn_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "states:StartExecution"
        Resource = aws_sfn_state_machine.cost_optimizer_workflow.arn
      }
    ]
  })
}

resource "aws_cloudwatch_event_target" "workflow_target" {
  rule      = aws_cloudwatch_event_rule.daily_scan.name
  target_id = "${var.project_name}-workflow-target"
  arn       = aws_sfn_state_machine.cost_optimizer_workflow.arn
  role_arn  = aws_iam_role.eventbridge_sfn_role.arn
}

output "eventbridge_rule_name" {
  value = aws_cloudwatch_event_rule.daily_scan.name
}
