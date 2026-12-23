mock_provider "helm" {}
mock_provider "kubernetes" {}

variables {
  kubeconfig_path    = "/unused-offline-kubeconfig"
  kube_context       = "course-test"
  gitops_repo_url    = "https://github.com/diagnosel/example-course-gitops.git"
  ecr_repository_url = "123456789012.dkr.ecr.eu-north-1.amazonaws.com/final-project-django"
  django_helm_values = {
    database = { enabled = false }
    config = {
      POSTGRES_HOST    = "final-project-db.example.invalid"
      POSTGRES_PORT    = "5432"
      POSTGRES_DB      = "course_db"
      POSTGRES_SSLMODE = "require"
    }
  }
}

run "jenkins_uses_persistent_internal_controller_and_separate_agent" {
  command = apply
  module { source = "../modules/jenkins" }
  assert {
    condition = (
      helm_release.jenkins.namespace == "jenkins" &&
      helm_release.jenkins.chart == "jenkins" &&
      helm_release.jenkins.version == "5.15.9" &&
      helm_release.jenkins.atomic &&
      yamldecode(helm_release.jenkins.values[0]).controller.numExecutors == 0 &&
      yamldecode(helm_release.jenkins.values[0]).controller.serviceType == "ClusterIP" &&
      yamldecode(helm_release.jenkins.values[0]).serviceAccountAgent.name == "jenkins-agent" &&
      yamldecode(helm_release.jenkins.values[0]).persistence.storageClass == "course-gp3"
    )
    error_message = "Keep the controller private, use the build-agent account and keep Jenkins data on EBS."
  }
  assert {
    condition = (
      yamldecode(yamldecode(helm_release.jenkins.values[1]).controller.JCasC.configScripts["course-environment"]).jenkins.globalNodeProperties[0].envVars.env[0].value == var.ecr_repository_url &&
      yamldecode(yamldecode(helm_release.jenkins.values[1]).controller.JCasC.configScripts["course-environment"]).jenkins.globalNodeProperties[0].envVars.env[1].value == var.gitops_repo_url
    )
    error_message = "SCM-triggered builds must receive the same registry and GitOps URL as Terraform."
  }
}

run "argo_cd_installs_before_the_application_chart" {
  command = apply
  module { source = "../modules/argo_cd" }
  assert {
    condition = (
      helm_release.argo_cd.chart == "argo-cd" &&
      helm_release.argo_cd.version == "10.20.9" &&
      helm_release.argo_cd.namespace == "argocd" &&
      helm_release.applications.namespace == "argocd" &&
      yamldecode(helm_release.applications.values[0]).repository.url == var.gitops_repo_url &&
      jsonencode(yamldecode(helm_release.applications.values[0]).application.helmValues) == jsonencode(var.django_helm_values) &&
      yamldecode(helm_release.argo_cd.values[0]).server.service.type == "ClusterIP"
    )
    error_message = "Connect the Application to the selected GitOps repository and keep Argo CD private."
  }
}

run "platform_uses_encrypted_wait_for_consumer_ebs" {
  command = apply
  assert {
    condition = (
      kubernetes_storage_class_v1.jenkins.storage_provisioner == "ebs.csi.aws.com" &&
      kubernetes_storage_class_v1.jenkins.volume_binding_mode == "WaitForFirstConsumer" &&
      kubernetes_storage_class_v1.jenkins.parameters["encrypted"] == "true" &&
      output.gitops_repository == var.gitops_repo_url
    )
    error_message = "The Jenkins volume needs encrypted gp3 and scheduling-aware binding."
  }
  assert {
    condition = (
      output.prometheus_access_command == "kubectl -n monitoring port-forward svc/prometheus-server 9090:80 --address 127.0.0.1" &&
      output.grafana_access_command == "kubectl -n monitoring port-forward svc/grafana 3000:80 --address 127.0.0.1"
    )
    error_message = "Expose local port-forward commands for both monitoring services."
  }
}

run "monitoring_releases_use_internal_services_and_project_files" {
  command = apply
  module { source = "../modules/monitoring" }

  assert {
    condition = (
      helm_release.prometheus.name == "prometheus" &&
      helm_release.prometheus.namespace == "monitoring" &&
      helm_release.prometheus.create_namespace &&
      helm_release.prometheus.version == "31.3.1" &&
      yamldecode(helm_release.prometheus.values[0]).server.service.type == "ClusterIP" &&
      helm_release.grafana.name == "grafana" &&
      helm_release.grafana.namespace == helm_release.prometheus.namespace &&
      helm_release.grafana.version == "15.5.3" &&
      yamldecode(helm_release.grafana.values[0]).service.type == "ClusterIP" &&
      yamldecode(helm_release.grafana.values[0]).admin.existingSecret == "grafana-admin"
    )
    error_message = "Use separate pinned monitoring charts, internal services and an existing admin Secret."
  }
  assert {
    condition = (
      yamldecode(helm_release.grafana.values[0]).datasources["datasources.yaml"].datasources[0].url == "http://prometheus-server.monitoring.svc:80" &&
      jsondecode(yamldecode(helm_release.grafana.values[1]).dashboards.course["django-scaling"].json).uid == "course-django-scaling"
    )
    error_message = "Provision the Prometheus data source and Django dashboard from the project files."
  }
}

run "application_source_must_be_a_separate_personal_repository" {
  command = plan
  variables { gitops_repo_url = "https://github.com/diagnosel/goit-devops.git" }
  expect_failures = [var.gitops_repo_url]
}

run "another_owner_is_rejected" {
  command = plan
  variables { gitops_repo_url = "https://github.com/other/example.git" }
  expect_failures = [var.gitops_repo_url]
}

run "source_repository_is_rejected_with_mixed_case" {
  command = plan
  variables { gitops_repo_url = "https://github.com/diagnosel/GoIT-DevOps.git" }
  expect_failures = [var.gitops_repo_url]
}
