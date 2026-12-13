resource "helm_release" "jenkins" {
  name             = "jenkins"
  namespace        = "jenkins"
  create_namespace = true
  repository       = "https://charts.jenkins.io"
  chart            = "jenkins"
  version          = var.chart_version
  values = [file("${path.module}/values.yaml"), yamlencode({
    controller = {
      JCasC = {
        configScripts = {
          "course-environment" = yamlencode({
            jenkins = {
              globalNodeProperties = [{ envVars = { env = [
                { key = "ECR_REPOSITORY", value = var.ecr_repository_url },
                { key = "GITOPS_REPO_URL", value = var.gitops_repo_url }
              ] } }]
            }
          })
        }
      }
    }
  })]
  atomic      = true
  timeout     = 900
  max_history = 3
}
