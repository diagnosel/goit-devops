output "access_command" {
  value = "kubectl -n argocd port-forward service/argocd-server 8443:443 --address 127.0.0.1"
}

output "initial_password_command" {
  value = "kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 --decode"
}
