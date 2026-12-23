resource "aws_db_parameter_group" "standard" {
  count = var.use_aurora ? 0 : 1

  name_prefix = "${var.name}-${replace(local.family, ".", "-")}-"
  family      = local.family

  dynamic "parameter" {
    for_each = local.parameters
    content {
      name         = parameter.key
      value        = parameter.value.value
      apply_method = parameter.value.apply_method
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_db_instance" "standard" {
  count = var.use_aurora ? 0 : 1

  identifier                  = var.name
  engine                      = var.engine
  engine_version              = local.engine_version
  instance_class              = local.instance_class
  db_name                     = var.db_name
  username                    = var.username
  manage_master_user_password = true
  port                        = local.port
  allocated_storage           = var.allocated_storage
  storage_type                = "gp3"
  storage_encrypted           = true
  multi_az                    = var.multi_az
  publicly_accessible         = false

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.this.id]
  parameter_group_name   = aws_db_parameter_group.standard[0].name

  backup_retention_period   = var.backup_retention_period
  skip_final_snapshot       = var.skip_final_snapshot
  final_snapshot_identifier = var.skip_final_snapshot ? null : "${var.name}-final"
}
