provider "helm" {
  kubernetes = {
    config_path    = var.kubeconfig_path
    config_context = var.kube_context
  }
}

provider "kubernetes" {
  config_path    = var.kubeconfig_path
  config_context = var.kube_context
}

resource "kubernetes_storage_class_v1" "jenkins" {
  metadata { name = "course-gp3" }
  storage_provisioner    = "ebs.csi.aws.com"
  volume_binding_mode    = "WaitForFirstConsumer"
  reclaim_policy         = "Delete"
  allow_volume_expansion = true
  parameters = {
    type      = "gp3"
    encrypted = "true"
  }
}

module "jenkins" {
  source             = "../modules/jenkins"
  ecr_repository_url = var.ecr_repository_url
  gitops_repo_url    = var.gitops_repo_url
  depends_on         = [kubernetes_storage_class_v1.jenkins]
}

module "argo_cd" {
  source             = "../modules/argo_cd"
  gitops_repo_url    = var.gitops_repo_url
  django_helm_values = var.django_helm_values
}

module "monitoring" {
  source = "../modules/monitoring"
}
