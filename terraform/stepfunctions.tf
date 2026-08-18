resource "aws_iam_role" "step_functions_role" {
  name = "${var.project_name}-stepfunctions-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "states.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy" "step_functions_policy" {
  name = "${var.project_name}-stepfunctions-policy"
  role = aws_iam_role.step_functions_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = "lambda:InvokeFunction"
        Resource = [
          aws_lambda_function.scanner.arn,
          aws_lambda_function.notifier.arn,
          aws_lambda_function.remediator.arn
        ]
      },
      {
        Effect   = "Allow"
        Action   = "sns:Publish"
        Resource = aws_sns_topic.remediation_approval.arn
      }
    ]
  })
}

resource "aws_sfn_state_machine" "cost_optimizer_workflow" {
  name     = "${var.project_name}-workflow"
  role_arn = aws_iam_role.step_functions_role.arn

  definition = jsonencode({
    Comment = "Scans for waste, notifies via Slack, waits for human approval, then remediates"
    StartAt = "ScanForWaste"
    States = {
      ScanForWaste = {
        Type     = "Task"
        Resource = aws_lambda_function.scanner.arn
        Next     = "NotifyFindings"
      }
      NotifyFindings = {
        Type     = "Task"
        Resource = aws_lambda_function.notifier.arn
        Next     = "WaitForApproval"
      }
      WaitForApproval = {
        Type     = "Task"
        Resource = "arn:aws:states:::sns:publish.waitForTaskToken"
        Parameters = {
          TopicArn = aws_sns_topic.remediation_approval.arn
          Message  = "Cost Optimizer found waste and is ready to remediate. Reply with approval via the callback token: $$.Task.Token"
        }
        Next = "RemediateFindings"
      }
      RemediateFindings = {
        Type     = "Task"
        Resource = aws_lambda_function.remediator.arn
        End      = true
      }
    }
  })

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

output "state_machine_arn" {
  value = aws_sfn_state_machine.cost_optimizer_workflow.arn
}
