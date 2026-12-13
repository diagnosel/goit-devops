output "state_bucket_url" {
  value = module.s3_backend.bucket_url
}

output "lock_table_name" {
  value = module.s3_backend.table_name
}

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
