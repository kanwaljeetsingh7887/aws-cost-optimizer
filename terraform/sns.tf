resource "aws_sns_topic" "remediation_approval" {
  name = "${var.project_name}-remediation-approval"
}

resource "aws_sns_topic_subscription" "approval_email" {
  topic_arn = aws_sns_topic.remediation_approval.arn
  protocol  = "email"
  endpoint  = "your-email@example.com" # CHANGE THIS to your real email
}

output "approval_topic_arn" {
  value = aws_sns_topic.remediation_approval.arn
}
