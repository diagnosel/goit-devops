variable "cluster_name" {
  description = "Name of the course EKS cluster."
  type        = string
}

variable "ecr_repository_arn" {
  description = "Only ECR repository that the build agent may push to."
  type        = string
}

variable "kubernetes_version" {
  description = "Kubernetes version supported by EKS."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs across at least two availability zones."
  type        = list(string)
  validation {
    condition     = length(toset(var.private_subnet_ids)) >= 2
    error_message = "Provide at least two different private subnet IDs."
  }
}

variable "aws_account_id" {
  description = "Expected AWS account for the cluster administrator."
  type        = string
}

variable "admin_principal_arn" {
  description = "IAM role or user ARN to grant lab cluster admin access."
  type        = string
  validation {
    condition     = can(regex("^arn:aws:iam::[0-9]{12}:(role|user)/.+$", var.admin_principal_arn))
    error_message = "Use an IAM role or user ARN, not a temporary STS session ARN."
  }
}

variable "admin_cidrs" {
  description = "Allowed public IPv4 CIDRs for the Kubernetes API."
  type        = list(string)
  validation {
    condition = length(var.admin_cidrs) > 0 && alltrue([
      for cidr in var.admin_cidrs : can(cidrnetmask(cidr)) && try(tonumber(split("/", cidr)[1]) > 0, false)
    ])
    error_message = "Provide specific IPv4 CIDRs, normally /32. World-open /0 access is not allowed."
  }
}
