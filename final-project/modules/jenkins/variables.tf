variable "chart_version" {
  description = "Pinned Jenkins Helm chart version."
  type        = string
  default     = "5.15.9"
}

variable "ecr_repository_url" {
  description = "ECR URL passed to build agents as ECR_REPOSITORY."
  type        = string
}

variable "gitops_repo_url" {
  description = "Same GitOps URL used by the Argo CD Application."
  type        = string
}
