output "access_command" {
  value = "kubectl -n jenkins port-forward service/jenkins 8080:8080 --address 127.0.0.1"
}
