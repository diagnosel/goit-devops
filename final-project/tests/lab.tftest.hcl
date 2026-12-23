mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::123456789012:role/example-test-role" }
  }
  mock_resource "aws_db_instance" {
    defaults = {
      address = "final-project-db.example.invalid"
      master_user_secret = [{
        secret_arn = "arn:aws:secretsmanager:eu-north-1:123456789012:secret:example-rds-master"
      }]
    }
  }
}

run "backend_keeps_state_private_versioned_and_lockable" {
  command = apply
  module { source = "./modules/s3-backend" }
  variables {
    bucket_name = "example-final-project-test-state"
    table_name  = "final-project-locks"
  }
  assert {
    condition = (
      aws_s3_bucket_versioning.state.versioning_configuration[0].status == "Enabled" &&
      aws_s3_bucket_public_access_block.state.block_public_acls &&
      aws_s3_bucket_public_access_block.state.block_public_policy &&
      aws_s3_bucket_public_access_block.state.ignore_public_acls &&
      aws_s3_bucket_public_access_block.state.restrict_public_buckets &&
      one(aws_s3_bucket_server_side_encryption_configuration.state.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "AES256" &&
      aws_dynamodb_table.locks.hash_key == "LockID" &&
      one(aws_dynamodb_table.locks.attribute).type == "S"
    )
    error_message = "Keep encrypted, private, versioned state and a String LockID key."
  }
}

run "subnets_have_routes_and_cluster_discovery_tags" {
  command = apply
  module { source = "./modules/vpc" }
  variables {
    vpc_cidr_block     = "10.0.0.0/16"
    public_subnets     = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
    private_subnets    = ["10.0.4.0/24", "10.0.5.0/24", "10.0.6.0/24"]
    availability_zones = ["eu-north-1a", "eu-north-1b", "eu-north-1c"]
    vpc_name           = "final-project-test"
    cluster_name       = "final-project-test-eks"
  }
  assert {
    condition = (
      length(aws_subnet.public) == 3 && length(aws_subnet.private) == 3 &&
      alltrue([for subnet in aws_subnet.public : subnet.tags["kubernetes.io/role/elb"] == "1"]) &&
      alltrue([for subnet in aws_subnet.private : subnet.tags["kubernetes.io/role/internal-elb"] == "1" && !subnet.map_public_ip_on_launch]) &&
      alltrue([for subnet in aws_subnet.public : subnet.tags["kubernetes.io/cluster/final-project-test-eks"] == "shared"]) &&
      alltrue([for subnet in aws_subnet.private : subnet.tags["kubernetes.io/cluster/final-project-test-eks"] == "shared"]) &&
      aws_route.public_internet.gateway_id == aws_internet_gateway.this.id &&
      aws_route.private_internet.nat_gateway_id == aws_nat_gateway.this.id &&
      length(aws_route_table_association.public) == 3 && length(aws_route_table_association.private) == 3
    )
    error_message = "All subnet pairs need correct routes and EKS load balancer discovery tags."
  }
}

run "eks_uses_private_x86_nodes_and_explicit_admin_access" {
  command = apply
  module { source = "./modules/eks" }
  variables {
    cluster_name        = "final-project-test-eks"
    kubernetes_version  = "1.37"
    ecr_repository_arn  = "arn:aws:ecr:eu-north-1:123456789012:repository/final-project-test-django"
    private_subnet_ids  = ["subnet-00000000000000001", "subnet-00000000000000002", "subnet-00000000000000003"]
    aws_account_id      = "123456789012"
    admin_principal_arn = "arn:aws:iam::123456789012:role/example-course-admin"
    admin_cidrs         = ["203.0.113.10/32"]
  }
  assert {
    condition = (
      aws_eks_cluster.this.vpc_config[0].endpoint_private_access &&
      aws_eks_cluster.this.vpc_config[0].endpoint_public_access &&
      toset(aws_eks_cluster.this.vpc_config[0].public_access_cidrs) == toset(var.admin_cidrs) &&
      aws_eks_cluster.this.access_config[0].authentication_mode == "API" &&
      !aws_eks_cluster.this.access_config[0].bootstrap_cluster_creator_admin_permissions &&
      aws_eks_cluster.this.upgrade_policy[0].support_type == "STANDARD"
    )
    error_message = "Use restricted API access, a private endpoint and standard version support."
  }
  assert {
    condition = (
      toset(aws_eks_node_group.workers.subnet_ids) == toset(var.private_subnet_ids) &&
      aws_eks_node_group.workers.ami_type == "AL2023_x86_64_STANDARD" &&
      toset(aws_eks_node_group.workers.instance_types) == toset(["c7i-flex.large"]) &&
      aws_eks_node_group.workers.scaling_config[0].desired_size == 2 &&
      aws_eks_node_group.workers.scaling_config[0].max_size == 2
    )
    error_message = "The lab needs two x86 workers in private subnets, separate from pod scaling."
  }
  assert {
    condition = (
      aws_eks_access_entry.admin.principal_arn == var.admin_principal_arn &&
      aws_eks_access_policy_association.admin.policy_arn == "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy" &&
      aws_eks_access_policy_association.admin.access_scope[0].type == "cluster" &&
      aws_eks_addon.metrics_server.addon_name == "metrics-server" &&
      contains([for policy in aws_iam_role_policy_attachment.worker : policy.policy_arn], "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPullOnly")
    )
    error_message = "Provide named admin access, Metrics Server and ECR image-pull permissions."
  }
}

run "build_identity_can_push_only_to_the_course_repository" {
  command = apply
  module { source = "./modules/eks" }
  variables {
    cluster_name        = "final-project-test-eks"
    kubernetes_version  = "1.37"
    private_subnet_ids  = ["subnet-00000000000000001", "subnet-00000000000000002"]
    aws_account_id      = "123456789012"
    admin_principal_arn = "arn:aws:iam::123456789012:role/example-course-admin"
    admin_cidrs         = ["203.0.113.10/32"]
    ecr_repository_arn  = "arn:aws:ecr:eu-north-1:123456789012:repository/final-project-test-django"
  }
  assert {
    condition = (
      aws_eks_addon.pod_identity.addon_name == "eks-pod-identity-agent" &&
      aws_eks_pod_identity_association.build_agent.namespace == "jenkins" &&
      aws_eks_pod_identity_association.build_agent.service_account == "jenkins-agent" &&
      jsondecode(aws_iam_role_policy.build_agent.policy).Statement[1].Resource == var.ecr_repository_arn &&
      !contains(jsondecode(aws_iam_role_policy.build_agent.policy).Statement[1].Action, "ecr:*") &&
      jsondecode(aws_iam_role.build_agent.assume_role_policy).Statement[0].Condition.StringEquals["aws:RequestTag/kubernetes-service-account"] == "jenkins-agent"
    )
    error_message = "Only the dedicated agent identity may push to the course ECR repository."
  }
  assert {
    condition = (
      aws_eks_addon.ebs_csi.addon_name == "aws-ebs-csi-driver" &&
      one(aws_eks_addon.ebs_csi.pod_identity_association).service_account == "ebs-csi-controller-sa"
    )
    error_message = "Jenkins persistent storage needs an EBS CSI identity and add-on."
  }
}

run "world_open_api_access_is_rejected" {
  command = plan
  module { source = "./modules/eks" }
  variables {
    cluster_name        = "final-project-test-eks"
    kubernetes_version  = "1.37"
    ecr_repository_arn  = "arn:aws:ecr:eu-north-1:123456789012:repository/final-project-test-django"
    private_subnet_ids  = ["subnet-00000000000000001", "subnet-00000000000000002"]
    aws_account_id      = "123456789012"
    admin_principal_arn = "arn:aws:iam::123456789012:role/example-course-admin"
    admin_cidrs         = ["0.0.0.0/0"]
  }
  expect_failures = [var.admin_cidrs]
}

run "another_account_cannot_be_the_cluster_admin" {
  command = plan
  module { source = "./modules/eks" }
  variables {
    cluster_name        = "final-project-test-eks"
    kubernetes_version  = "1.37"
    ecr_repository_arn  = "arn:aws:ecr:eu-north-1:123456789012:repository/final-project-test-django"
    private_subnet_ids  = ["subnet-00000000000000001", "subnet-00000000000000002"]
    aws_account_id      = "123456789012"
    admin_principal_arn = "arn:aws:iam::999999999999:role/example-course-admin"
    admin_cidrs         = ["203.0.113.10/32"]
  }
  expect_failures = [aws_eks_cluster.this]
}

run "ecr_enables_scanning_and_account_only_push_pull" {
  command = apply
  module { source = "./modules/ecr" }
  variables {
    ecr_name     = "final-project-test-django"
    scan_on_push = true
  }
  assert {
    condition = (
      aws_ecr_repository.this.image_scanning_configuration[0].scan_on_push &&
      aws_ecr_repository.this.image_tag_mutability == "IMMUTABLE" &&
      jsondecode(aws_ecr_repository_policy.this.policy).Statement[0].Principal.AWS == "arn:aws:iam::123456789012:root" &&
      length(jsondecode(aws_ecr_repository_policy.this.policy).Statement[0].Action) == 7 &&
      !contains(jsondecode(aws_ecr_repository_policy.this.policy).Statement[0].Action, "ecr:*")
    )
    error_message = "Keep image scanning, immutable tags and the account's push/pull policy."
  }
}

run "root_uses_final_project_network_registry_and_cluster" {
  command = apply
  variables {
    aws_account_id      = "123456789012"
    admin_principal_arn = "arn:aws:iam::123456789012:role/example-course-admin"
    admin_cidrs         = ["203.0.113.10/32"]
  }
  assert {
    condition = (
      length(output.private_subnet_ids) == 3 && length(output.public_subnet_ids) == 3 &&
      output.cluster_name == "final-project-eks" &&
      output.ecr_repository_name == "final-project-django"
    )
    error_message = "Use the final-project VPC, cluster and image repository."
  }
}

run "root_connects_private_rds_to_django" {
  command = apply
  variables {
    aws_account_id      = "123456789012"
    admin_principal_arn = "arn:aws:iam::123456789012:role/example-course-admin"
    admin_cidrs         = ["203.0.113.10/32"]
  }

  assert {
    condition = (
      toset(module.rds.subnet_ids) == toset(module.vpc.private_subnet_ids) &&
      aws_vpc_security_group_ingress_rule.rds_from_eks.security_group_id == module.rds.security_group_id &&
      aws_vpc_security_group_ingress_rule.rds_from_eks.referenced_security_group_id == module.eks.cluster_security_group_id &&
      aws_vpc_security_group_ingress_rule.rds_from_eks.cidr_ipv4 == null &&
      aws_vpc_security_group_ingress_rule.rds_from_eks.ip_protocol == "tcp" &&
      aws_vpc_security_group_ingress_rule.rds_from_eks.from_port == 5432 &&
      aws_vpc_security_group_ingress_rule.rds_from_eks.to_port == 5432
    )
    error_message = "Use the private VPC subnets and allow PostgreSQL from the EKS security group."
  }

  assert {
    condition = (
      !output.django_helm_values.database.enabled &&
      output.django_helm_values.config == {
        POSTGRES_HOST    = "final-project-db.example.invalid"
        POSTGRES_PORT    = "5432"
        POSTGRES_DB      = "course_db"
        POSTGRES_SSLMODE = "require"
      } &&
      output.db_master_user_secret_arn == "arn:aws:secretsmanager:eu-north-1:123456789012:secret:example-rds-master"
    )
    error_message = "Send the RDS connection settings to Django and export the master secret ARN for setup."
  }
}
