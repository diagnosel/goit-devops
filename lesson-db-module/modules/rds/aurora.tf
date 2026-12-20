resource "aws_rds_cluster_parameter_group" "aurora" {
  count = var.use_aurora ? 1 : 0

  name_prefix = "${var.name}-${local.family}-"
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

resource "aws_rds_cluster" "aurora" {
  count = var.use_aurora ? 1 : 0

  cluster_identifier          = "${var.name}-cluster"
  engine                      = "aurora-postgresql"
  engine_version              = local.engine_version
  database_name               = var.db_name
  master_username             = var.username
  manage_master_user_password = true
  port                        = local.port
  storage_encrypted           = true

  db_subnet_group_name            = aws_db_subnet_group.this.name
  vpc_security_group_ids          = [aws_security_group.this.id]
  db_cluster_parameter_group_name = aws_rds_cluster_parameter_group.aurora[0].name

  backup_retention_period   = var.backup_retention_period
  skip_final_snapshot       = var.skip_final_snapshot
  final_snapshot_identifier = var.skip_final_snapshot ? null : "${var.name}-final"
}

resource "aws_rds_cluster_instance" "writer" {
  count = var.use_aurora ? 1 : 0

  identifier           = "${var.name}-writer"
  cluster_identifier   = aws_rds_cluster.aurora[0].id
  instance_class       = local.instance_class
  engine               = aws_rds_cluster.aurora[0].engine
  db_subnet_group_name = aws_db_subnet_group.this.name
  publicly_accessible  = false
  promotion_tier       = 0
}

resource "aws_rds_cluster_instance" "reader" {
  count = var.use_aurora ? var.aurora_replica_count : 0

  identifier           = "${var.name}-reader-${count.index + 1}"
  cluster_identifier   = aws_rds_cluster.aurora[0].id
  instance_class       = local.instance_class
  engine               = aws_rds_cluster.aurora[0].engine
  db_subnet_group_name = aws_db_subnet_group.this.name
  publicly_accessible  = false
  promotion_tier       = 1

  depends_on = [aws_rds_cluster_instance.writer]
}
