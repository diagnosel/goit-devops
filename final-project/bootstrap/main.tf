terraform {
  required_version = ">= 1.7, < 2.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "6.74.0"
    }
  }
}

provider "aws" {
  region              = "eu-north-1"
  allowed_account_ids = [var.aws_account_id]

  default_tags {
    tags = { Project = "final-project", Purpose = "course-lab" }
  }
}

variable "aws_account_id" {
  description = "Expected personal or course AWS account ID."
  type        = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "Provide a 12-digit personal or course AWS account ID."
  }
}

variable "state_bucket_suffix" {
  description = "New suffix for this run's state bucket. Use 8 to 16 lowercase letters or digits."
  type        = string
  validation {
    condition     = can(regex("^[a-z0-9]{8,16}$", var.state_bucket_suffix))
    error_message = "Use 8 to 16 lowercase letters or digits."
  }
}

module "s3_backend" {
  source      = "../modules/s3-backend"
  bucket_name = "diagnosel-final-project-state-${var.aws_account_id}-${var.state_bucket_suffix}"
  table_name  = "final-project-locks"
}

output "state_bucket_url" {
  value = module.s3_backend.bucket_url
}

output "lock_table_name" {
  value = module.s3_backend.table_name
}

output "backend_config" {
  description = "Write this output to backend.hcl for both remote state roots."
  value       = <<-HCL
    bucket              = ${jsonencode(trimprefix(module.s3_backend.bucket_url, "s3://"))}
    allowed_account_ids = ${jsonencode([var.aws_account_id])}
  HCL
}
