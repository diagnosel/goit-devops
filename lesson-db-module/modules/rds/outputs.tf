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
