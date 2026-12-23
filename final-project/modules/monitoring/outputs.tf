output "prometheus_access_command" {
  value = "kubectl -n ${helm_release.prometheus.namespace} port-forward svc/prometheus-server 9090:80 --address 127.0.0.1"
}

output "grafana_access_command" {
  value = "kubectl -n ${helm_release.grafana.namespace} port-forward svc/grafana 3000:80 --address 127.0.0.1"
}
