output "jenkins_access_command" {
  value = module.jenkins.access_command
}

output "jenkins_initial_password_command" {
  value = module.jenkins.initial_password_command
}

output "argo_cd_access_command" {
  value = module.argo_cd.access_command
}

output "argo_cd_initial_password_command" {
  value = module.argo_cd.initial_password_command
}

output "gitops_repository" {
  value = var.gitops_repo_url
}

output "prometheus_access_command" {
  value = module.monitoring.prometheus_access_command
}

output "grafana_access_command" {
  value = module.monitoring.grafana_access_command
}
