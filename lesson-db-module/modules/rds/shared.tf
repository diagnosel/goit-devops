locals {
  engine_version = coalesce(var.engine_version, var.engine == "mysql" ? "8.4" : "16")
  version_parts  = split(".", local.engine_version)
  family = var.use_aurora ? "aurora-postgresql${local.version_parts[0]}" : (
    var.engine == "mysql" ? "mysql${join(".", slice(local.version_parts, 0, min(2, length(local.version_parts))))}" : "postgres${local.version_parts[0]}"
  )
  port           = var.engine == "mysql" ? 3306 : 5432
  instance_class = coalesce(var.instance_class, var.use_aurora ? "db.t4g.medium" : "db.t4g.micro")

  postgres_parameters = {
    max_connections = { value = "100", apply_method = "pending-reboot" }
    log_statement   = { value = "ddl", apply_method = "immediate" }
    work_mem        = { value = "4096", apply_method = "immediate" }
  }
  mysql_parameters = {
    max_connections  = { value = "100", apply_method = "pending-reboot" }
    general_log      = { value = "0", apply_method = "immediate" }
    sort_buffer_size = { value = "262144", apply_method = "immediate" }
  }
  parameters = merge(var.engine == "mysql" ? local.mysql_parameters : local.postgres_parameters, var.parameters)
}

resource "aws_db_subnet_group" "this" {
  name       = "${var.name}-db"
  subnet_ids = var.subnet_ids

  lifecycle {
    precondition {
      condition     = !var.use_aurora || (var.engine == "postgres" && !var.multi_az)
      error_message = "Use engine = postgres and multi_az = false for Aurora. Set aurora_replica_count for readers."
    }
    precondition {
      condition     = var.engine != "mysql" || length(local.version_parts) >= 2
      error_message = "MySQL needs a major and minor version to select its parameter group family."
    }
  }
}

resource "aws_security_group" "this" {
  name        = "${var.name}-db"
  description = "Database access from approved networks"
  vpc_id      = var.vpc_id
}

resource "aws_vpc_security_group_ingress_rule" "database" {
  for_each = var.allowed_cidrs

  security_group_id = aws_security_group.this.id
  cidr_ipv4         = each.value
  ip_protocol       = "tcp"
  from_port         = local.port
  to_port           = local.port
}
