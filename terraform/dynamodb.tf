resource "aws_dynamodb_table" "cost_findings" {
  name         = "${var.project_name}-findings"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "resource_id"
  range_key    = "detected_at"

  attribute {
    name = "resource_id"
    type = "S"
  }

  attribute {
    name = "detected_at"
    type = "S"
  }

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

output "findings_table_name" {
  value = aws_dynamodb_table.cost_findings.name
}
