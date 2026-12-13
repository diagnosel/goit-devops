mock_provider "helm" {}
mock_provider "kubernetes" {}

variables {
  kubeconfig_path    = "/unused-offline-kubeconfig"
  kube_context       = "course-test"
  gitops_repo_url    = "https://github.com/diagnosel/example-course-gitops.git"
  ecr_repository_url = "123456789012.dkr.ecr.eu-north-1.amazonaws.com/lesson-8-9-django"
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
