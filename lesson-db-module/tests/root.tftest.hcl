mock_provider "aws" {
  mock_resource "aws_rds_cluster" {
    defaults = { endpoint = "writer.example.test" }
  }

  mock_resource "aws_subnet" {
    defaults = { id = "subnet-00000000000000001" }
  }
}

override_resource {
  target = module.vpc.aws_subnet.private["eu-north-1b"]
  values = { id = "subnet-00000000000000002" }
}

override_resource {
  target = module.vpc.aws_subnet.private["eu-north-1c"]
  values = { id = "subnet-00000000000000003" }
}

variables {
  aws_account_id = "123456789012"
  use_aurora     = true
}

run "root_exports_aurora_connection" {
  command = apply

  assert {
    condition = (
      output.db_host == "writer.example.test" &&
      output.db_port == 5432 &&
      output.db_name == "app" &&
      output.db_security_group_id == module.rds.security_group_id
    )
    error_message = "The root configuration must pass the private network to the module and export the connection outputs."
  }
}
