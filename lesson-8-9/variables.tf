variable "aws_account_id" {
  description = "Expected personal or course AWS account ID."
  type        = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "Provide a 12-digit personal or course AWS account ID."
  }
}

variable "state_bucket_name" {
  description = "Unique state bucket name for this lab only."
  type        = string
}

variable "kubernetes_version" {
  description = "EKS version to confirm in standard support before an approved apply."
  type        = string
  default     = "1.37"
}

variable "admin_principal_arn" {
  description = "Permanent IAM role or user ARN for course cluster access, not an STS session ARN."
  type        = string
}

variable "admin_cidrs" {
  description = "Public IPv4 CIDRs allowed to reach the cluster API, normally your address with /32."
  type        = list(string)
}
