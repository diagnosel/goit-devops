output "access_command" {
  value = "kubectl -n argocd port-forward service/argocd-server 8443:443 --address 127.0.0.1"
}
