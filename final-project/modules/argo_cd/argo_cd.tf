resource "helm_release" "argo_cd" {
  name             = "argocd"
  namespace        = "argocd"
  create_namespace = true
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = var.chart_version
  values           = [file("${path.module}/values.yaml")]
  atomic           = true
  timeout          = 900
  max_history      = 3
}

resource "helm_release" "applications" {
  name      = "course-applications"
  namespace = "argocd"
  chart     = "${path.module}/charts"
  values = [yamlencode({
    repository  = { url = var.gitops_repo_url }
    application = { helmValues = var.django_helm_values }
  })]
  depends_on  = [helm_release.argo_cd]
  max_history = 3
}
