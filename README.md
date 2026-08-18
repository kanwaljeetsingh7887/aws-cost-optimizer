# CloudGuard — AWS Cost Optimization & Auto-Remediation Platform

A serverless platform that automatically detects wasted AWS resources (idle EC2 instances, unattached EBS volumes, unused Elastic IPs), reports estimated savings to Slack, and safely remediates them after human approval — all provisioned with Terraform and visualized on a self-hosted Grafana dashboard.

## Architecture

```
EventBridge (daily cron)
        │
        ▼
Step Functions Workflow
        │
        ├─► Scanner Lambda ──► DynamoDB (findings) + CloudWatch (metrics)
        │
        ├─► Notifier Lambda ──► Slack Webhook (daily report)
        │
        ├─► WaitForApproval (SNS + task token — pauses for human approval)
        │
        └─► Remediator Lambda ──► Stops/deletes tagged resources only
                                    (AutoManaged=true, enforced via IAM Condition)

CloudWatch metrics ──► Grafana Dashboard (self-hosted on EC2 via Docker)
```

## Key Design Decisions

- **Tag-based safety guardrail**: The Remediator only acts on resources explicitly tagged `AutoManaged=true` — enforced both in application logic and at the IAM policy level (`Condition` block), so AWS itself blocks any action on untagged resources.
- **Fail-closed logic**: Any uncertainty (missing tag, API error) results in skipping the resource, never acting on it.
- **Least-privilege IAM**: Each Lambda has its own dedicated role scoped to exactly what it needs — no shared or overly broad permissions.
- **Human-in-the-loop approval**: Uses Step Functions' `waitForTaskToken` pattern with SNS — the workflow genuinely pauses (no polling cost) until a human approves via callback token.
- **Remote Terraform state**: A separate `bootstrap/` project (using local state) creates the S3 bucket + DynamoDB lock table needed for the main project's remote backend, solving the chicken-and-egg problem of needing a backend to create a backend.

## Tech Stack

| Component | Tool |
|---|---|
| Infrastructure as Code | Terraform |
| Compute | AWS Lambda (Python 3.12 + boto3) |
| Scheduling | Amazon EventBridge |
| Orchestration | AWS Step Functions |
| Storage | Amazon DynamoDB |
| Notifications | Slack Incoming Webhook |
| Approval | Amazon SNS + Step Functions task tokens |
| Visualization | Grafana (self-hosted, Docker on EC2) |

## Project Structure

```
aws-cost-optimizer/
├── bootstrap/              # One-time setup: creates S3 state bucket + DynamoDB lock table
│   └── main.tf
├── terraform/               # Main infrastructure (remote state)
│   ├── backend.tf           # Backend config, provider, shared variables
│   ├── dynamodb.tf          # Findings table
│   ├── iam.tf                # IAM roles/policies for all Lambdas (least privilege)
│   ├── lambda.tf             # Lambda deployments
│   ├── eventbridge.tf        # Daily schedule trigger
│   ├── stepfunctions.tf      # Workflow orchestration
│   ├── sns.tf                 # Approval notification topic
│   └── terraform.tfvars.example
└── lambda_functions/
    ├── scanner/               # Detects idle EC2, unattached EBS, unused EIPs
    ├── notifier/               # Sends Slack report
    └── remediator/             # Safely stops/deletes tagged resources
```

## Setup

### 1. Prerequisites
- AWS CLI configured with a dedicated IAM profile (`cost-optimizer`)
- Terraform >= 1.5.0
- A Slack workspace with an Incoming Webhook configured

### 2. Bootstrap remote state
```bash
cd bootstrap
terraform init
terraform apply
```

### 3. Deploy main infrastructure
```bash
cd ../terraform
cp terraform.tfvars.example terraform.tfvars
# edit terraform.tfvars with your real Slack webhook URL

terraform init
terraform plan
terraform apply
```

### 4. Tag resources for auto-remediation eligibility
```bash
aws ec2 create-tags \
  --resources <resource-id> \
  --tags Key=AutoManaged,Value=true
```

### 5. Approve a pending remediation
```bash
aws stepfunctions send-task-success \
  --task-token "<token from SNS email>" \
  --task-output '{"findings": [...]}'
```

## Dashboard

Grafana is self-hosted on a small EC2 instance running Docker, connected to CloudWatch as a data source, visualizing:
- Total estimated monthly savings
- Findings detected over time
- Cost breakdown by resource type
- Findings count by resource type

## Future Improvements

- Replace hardcoded pricing estimates with the AWS Pricing API for exact figures
- Add detection for RDS oversizing and stale EBS snapshots
- Build an interactive Slack "Approve" button instead of manual CLI token approval
- Provision Grafana via Terraform instead of manual setup
- Add scheduled shutdown automation for dev/staging environments outside business hours

## License

MIT
