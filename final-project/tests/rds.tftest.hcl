mock_provider "aws" {
  mock_resource "aws_db_instance" {
    defaults = {
      master_user_secret = [{ secret_arn = "arn:aws:secretsmanager:eu-north-1:123456789012:secret:example-standard" }]
    }
  }

  mock_resource "aws_rds_cluster" {
    defaults = {
      master_user_secret = [{ secret_arn = "arn:aws:secretsmanager:eu-north-1:123456789012:secret:example-aurora" }]
    }
  }
}

variables {
  vpc_id        = "vpc-00000000000000001"
  subnet_ids    = ["subnet-00000000000000001", "subnet-00000000000000002"]
  allowed_cidrs = ["10.0.4.0/24"]
}

run "rds_postgresql" {
  command = apply
  module { source = "./modules/rds" }

  variables {
    multi_az = true
  }

  assert {
    condition = (
      length(aws_db_instance.standard) == 1 &&
      length(aws_rds_cluster.aurora) == 0 &&
      length(aws_rds_cluster_instance.writer) == 0 &&
      aws_db_instance.standard[0].engine == "postgres" &&
      aws_db_instance.standard[0].multi_az
    )
    error_message = "PostgreSQL must create one standard RDS instance with Multi-AZ enabled."
  }

  assert {
    condition = (
      aws_db_instance.standard[0].manage_master_user_password &&
      aws_db_instance.standard[0].storage_encrypted &&
      !aws_db_instance.standard[0].publicly_accessible &&
      aws_db_instance.standard[0].parameter_group_name == aws_db_parameter_group.standard[0].name &&
      aws_db_instance.standard[0].db_subnet_group_name == aws_db_subnet_group.this.name &&
      one(aws_db_instance.standard[0].vpc_security_group_ids) == aws_security_group.this.id &&
      aws_security_group.this.vpc_id == var.vpc_id &&
      output.master_user_secret_arn == "arn:aws:secretsmanager:eu-north-1:123456789012:secret:example-standard" &&
      toset(aws_db_subnet_group.this.subnet_ids) == toset(var.subnet_ids)
    )
    error_message = "RDS must use private subnets, the custom groups, encrypted storage and a managed password."
  }

  assert {
    condition = (
      aws_db_parameter_group.standard[0].family == "postgres16" &&
      toset([for parameter in aws_db_parameter_group.standard[0].parameter : parameter.name]) ==
      toset(["max_connections", "log_statement", "work_mem"]) &&
      output.host == aws_db_instance.standard[0].address &&
      output.port == 5432 &&
      aws_vpc_security_group_ingress_rule.database["10.0.4.0/24"].from_port == 5432 &&
      aws_vpc_security_group_ingress_rule.database["10.0.4.0/24"].to_port == 5432
    )
    error_message = "Use PostgreSQL parameters and expose only its database port to the configured network."
  }
}

run "rds_mysql" {
  command = apply
  module { source = "./modules/rds" }

  variables {
    engine = "mysql"
    parameters = {
      max_connections = { value = "120" }
    }
  }

  assert {
    condition = (
      length(aws_db_instance.standard) == 1 &&
      length(aws_rds_cluster.aurora) == 0 &&
      aws_db_instance.standard[0].engine == "mysql" &&
      aws_db_instance.standard[0].engine_version == "8.4" &&
      aws_db_parameter_group.standard[0].family == "mysql8.4" &&
      aws_db_parameter_group.standard[0].name_prefix == "${var.name}-mysql8-4-" &&
      tomap({ for parameter in aws_db_parameter_group.standard[0].parameter : parameter.name => parameter.value }) ==
      tomap({ max_connections = "120", general_log = "0", sort_buffer_size = "262144" })
    )
    error_message = "MySQL must use the MySQL defaults and apply the supplied limit."
  }

  assert {
    condition = (
      output.host == aws_db_instance.standard[0].address &&
      output.port == 3306 &&
      aws_db_instance.standard[0].port == 3306 &&
      aws_vpc_security_group_ingress_rule.database["10.0.4.0/24"].from_port == 3306 &&
      aws_vpc_security_group_ingress_rule.database["10.0.4.0/24"].to_port == 3306
    )
    error_message = "MySQL must use port 3306 in both the database and the security rule."
  }
}

run "aurora_postgresql" {
  command = apply
  module { source = "./modules/rds" }

  variables {
    use_aurora = true
  }

  assert {
    condition = (
      length(aws_db_instance.standard) == 0 &&
      length(aws_db_parameter_group.standard) == 0 &&
      length(aws_rds_cluster.aurora) == 1 &&
      length(aws_rds_cluster_instance.writer) == 1 &&
      length(aws_rds_cluster_instance.reader) == 0 &&
      aws_rds_cluster.aurora[0].engine == "aurora-postgresql" &&
      aws_rds_cluster_instance.writer[0].cluster_identifier == aws_rds_cluster.aurora[0].id
    )
    error_message = "Aurora must create one cluster and its initial writer only."
  }

  assert {
    condition = (
      aws_rds_cluster.aurora[0].manage_master_user_password &&
      aws_rds_cluster.aurora[0].storage_encrypted &&
      !aws_rds_cluster_instance.writer[0].publicly_accessible &&
      aws_rds_cluster.aurora[0].db_subnet_group_name == aws_db_subnet_group.this.name &&
      one(aws_rds_cluster.aurora[0].vpc_security_group_ids) == aws_security_group.this.id &&
      aws_rds_cluster.aurora[0].db_cluster_parameter_group_name == aws_rds_cluster_parameter_group.aurora[0].name &&
      aws_rds_cluster_parameter_group.aurora[0].family == "aurora-postgresql16" &&
      toset([for parameter in aws_rds_cluster_parameter_group.aurora[0].parameter : parameter.name]) ==
      toset(["max_connections", "log_statement", "work_mem"]) &&
      output.host == aws_rds_cluster.aurora[0].endpoint &&
      output.master_user_secret_arn == "arn:aws:secretsmanager:eu-north-1:123456789012:secret:example-aurora" &&
      output.port == 5432
    )
    error_message = "Aurora must use the shared networking, cluster parameters and cluster writer endpoint."
  }
}

run "aurora_rejects_mysql" {
  command = plan
  module { source = "./modules/rds" }

  variables {
    use_aurora = true
    engine     = "mysql"
  }

  expect_failures = [aws_db_subnet_group.this]
}
