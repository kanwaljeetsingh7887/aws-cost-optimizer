terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
  }

  backend "s3" {
    bucket         = "cost-optimizer-tfstate-<yourname>-2026" # CHANGE THIS - match bootstrap bucket name
    key            = "cost-optimizer/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "cost-optimizer-tf-lock"
    encrypt        = true
  }
}

provider "aws" {
  region  = var.aws_region
  profile = "cost-optimizer"
}

variable "aws_region" {
  description = "AWS region where resources will be created"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Name used as a prefix for all resources"
  type        = string
  default     = "cost-optimizer"
}

variable "environment" {
  description = "Environment name (dev/staging/prod)"
  type        = string
  default     = "dev"
}

variable "slack_webhook_url" {
  description = "Slack incoming webhook URL for notifications"
  type        = string
  sensitive   = true
  default     = ""
}

output "region" {
  value = var.aws_region
}

output "project_name" {
  value = var.project_name
}
