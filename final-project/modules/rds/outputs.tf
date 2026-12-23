output "host" {
  description = "Database hostname or Aurora writer endpoint."
  value       = var.use_aurora ? aws_rds_cluster.aurora[0].endpoint : aws_db_instance.standard[0].address
}

output "port" {
  description = "Database connection port."
  value       = local.port
}

output "db_name" {
  description = "Initial database name."
  value       = var.db_name
}

output "security_group_id" {
  description = "ID of the database security group."
  value       = aws_security_group.this.id
}

output "subnet_ids" {
  description = "Subnets in the database subnet group."
  value       = aws_db_subnet_group.this.subnet_ids
}

output "master_user_secret_arn" {
  description = "ARN of the RDS-managed secret for database setup."
  value = var.use_aurora ? (
    one(aws_rds_cluster.aurora[0].master_user_secret).secret_arn
    ) : (
    one(aws_db_instance.standard[0].master_user_secret).secret_arn
  )
}
