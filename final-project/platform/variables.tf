variable "kubeconfig_path" {
  description = "Path to the dedicated course kubeconfig."
  type        = string
}

variable "ecr_repository_url" {
  description = "ECR repository URL from the infrastructure output."
  type        = string
  validation {
    condition     = can(regex("^[0-9]{12}[.]dkr[.]ecr[.]eu-north-1[.]amazonaws[.]com/final-project-django$", var.ecr_repository_url))
    error_message = "Use the ECR repository URL from the course infrastructure."
  }
}

variable "kube_context" {
  description = "Exact context of the approved course cluster."
  type        = string
  validation {
    condition     = length(trimspace(var.kube_context)) > 0
    error_message = "Set an explicit course cluster context."
  }
}

variable "gitops_repo_url" {
  description = "Separate public HTTPS GitOps repository owned by diagnosel."
  type        = string
  validation {
    condition     = can(regex("^https://github[.]com/diagnosel/[A-Za-z0-9_.-]+[.]git$", var.gitops_repo_url)) && lower(var.gitops_repo_url) != "https://github.com/diagnosel/goit-devops.git"
    error_message = "Use a separate public Git repository owned by diagnosel."
  }
}

variable "django_helm_values" {
  description = "Database settings from the infrastructure django_helm_values output."
  type = object({
    database = object({ enabled = bool })
    config   = map(string)
  })
}
