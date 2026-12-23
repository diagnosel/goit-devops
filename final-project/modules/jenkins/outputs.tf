output "access_command" {
  value = "kubectl -n jenkins port-forward service/jenkins 8080:8080 --address 127.0.0.1"
}

output "initial_password_command" {
  value = "kubectl -n jenkins get secret jenkins -o jsonpath='{.data.jenkins-admin-password}' | base64 --decode"
}
