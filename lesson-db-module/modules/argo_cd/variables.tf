variable "chart_version" {
  description = "Pinned Argo CD Helm chart version."
  type        = string
  default     = "10.20.9"
}

variable "gitops_repo_url" {
  description = "Separate public GitOps repository."
  type        = string
}
