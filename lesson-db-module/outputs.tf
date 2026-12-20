output "db_host" {
  description = "Host for database connections. For Aurora, this is the cluster writer endpoint."
  value       = module.rds.host
}

output "db_port" {
  description = "Database port."
  value       = module.rds.port
}

output "db_name" {
  description = "Initial database name."
  value       = module.rds.db_name
}

output "db_security_group_id" {
  description = "ID of the database security group."
  value       = module.rds.security_group_id
}
