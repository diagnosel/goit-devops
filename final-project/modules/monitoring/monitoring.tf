resource "helm_release" "prometheus" {
  name             = "prometheus"
  namespace        = "monitoring"
  create_namespace = true
  repository       = "https://prometheus-community.github.io/helm-charts"
  chart            = "prometheus"
  version          = "31.3.1"
  values           = [file("${path.module}/prometheus-values.yaml")]
  atomic           = true
  max_history      = 3
}

resource "helm_release" "grafana" {
  name       = "grafana"
  namespace  = helm_release.prometheus.namespace
  repository = "https://grafana-community.github.io/helm-charts"
  chart      = "grafana"
  version    = "15.5.3"
  values = [
    file("${path.module}/grafana-values.yaml"),
    yamlencode({
      dashboards = {
        course = {
          "django-scaling" = { json = file("${path.module}/django-scaling.json") }
        }
      }
    }),
  ]
  atomic      = true
  max_history = 3
}
