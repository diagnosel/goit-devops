output "vpc_id" {
  value = module.vpc.vpc_id
}

output "public_subnet_ids" {
  value = module.vpc.public_subnet_ids
}

output "private_subnet_ids" {
  value = module.vpc.private_subnet_ids
}

output "ecr_repository_url" {
  value = module.ecr.repository_url
}

output "ecr_repository_name" {
  value = module.ecr.repository_name
}

output "cluster_name" {
  value = module.eks.cluster_name
}

output "cluster_endpoint" {
  value = module.eks.cluster_endpoint
}

output "kubeconfig_command" {
  description = "Run after approval with the profile identity matching admin_principal_arn. This output does not execute the command."
  value       = "aws eks update-kubeconfig --name ${module.eks.cluster_name} --region eu-north-1 --profile devops-course --kubeconfig ./kubeconfig"
}

output "db_master_user_secret_arn" {
  description = "ARN to use when setting up the Django database user."
  value       = module.rds.master_user_secret_arn
}

output "django_helm_values" {
  description = "Pass these database settings to the platform root."
  value = {
    database = { enabled = false }
    config = {
      POSTGRES_HOST    = module.rds.host
      POSTGRES_PORT    = tostring(module.rds.port)
      POSTGRES_DB      = module.rds.db_name
      POSTGRES_SSLMODE = "require"
    }
  }
}
