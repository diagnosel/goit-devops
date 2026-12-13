output "jenkins_access_command" {
  value = module.jenkins.access_command
}

output "argo_cd_access_command" {
  value = module.argo_cd.access_command
}

output "gitops_repository" {
  value = var.gitops_repo_url
}
