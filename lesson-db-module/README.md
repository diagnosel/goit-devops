# Lesson 10: Terraform database module

This project uses the VPC and state modules from Lesson 8-9. The main configuration calls only VPC and RDS. It includes the earlier course modules and the Django chart for reference. The DB subnets have no route to a NAT gateway.

## Run the local checks

The project requires Terraform 1.7 or later and keeps the AWS provider at 6.74.0. The local checks ran with Terraform 1.17.2 on Ubuntu ARM64.

```sh
terraform fmt -check -recursive
terraform init -backend=false -input=false -lockfile=readonly
terraform validate
terraform test
```

The tests use a mock AWS provider for all runs, including runs with `command = apply`. They check resource selection, groups, ports and output wiring. The tests do not start a database or check availability in an AWS Region.

## Select a database

Copy `terraform.tfvars.example` to `terraform.tfvars` and replace the example `aws_account_id` with your lab account ID. The default region is `eu-north-1`. If you change `aws_region`, also set three distinct `availability_zones` in that region.

| Mode | Inputs | Terraform resources | Default class |
| --- | --- | --- | --- |
| RDS PostgreSQL | `use_aurora = false`, `engine = "postgres"` | One RDS instance | `db.t4g.micro` |
| RDS MySQL | `use_aurora = false`, `engine = "mysql"` | One RDS instance | `db.t4g.micro` |
| Aurora PostgreSQL | `use_aurora = true`, `engine = "postgres"` | One cluster and one initial writer | `db.t4g.medium` |

For the versions checked in Stockholm, use `engine_version = "16.16"` for PostgreSQL or `engine_version = "8.4.13"` with `engine = "mysql"` for MySQL. For provisioned Aurora, set `use_aurora = true`, `engine = "postgres"`, `engine_version = "16.16"` and `instance_class = "db.t4g.medium"` on an AWS plan that supports it.

Use `engine_version` and `instance_class` to choose a supported version and class. The module derives the parameter group family from the engine and version. Standard RDS uses `multi_az` to add a standby. Aurora can add readers with `aurora_replica_count`. Changing the mode for an existing state can replace the database. Use a separate state for each mode you want to keep.

## AWS results

Live tests ran on 20 December 2026 in `eu-north-1a`. Both RDS instances used `db.t4g.micro`, 20 GiB of encrypted gp3 storage and private Single-AZ networking.

| Case | Version | Verified result |
| --- | --- | --- |
| RDS PostgreSQL | `16.16` | TLS verified the endpoint hostname. `SELECT 1` returned `1`. A temporary table returned the inserted value `10`. The DB reported `max_connections = 100`, `log_statement = ddl` and `work_mem = 4MB`. |
| RDS MySQL | `8.4.13` | TLS verified the endpoint hostname. `SELECT 1` returned `1`. A temporary table returned the inserted value `10`. The DB reported `max_connections = 100`, `general_log = 0` and `sort_buffer_size = 262144`. |
| Aurora PostgreSQL | `16.16` in the regional catalog | Local mock tests verified the cluster, initial writer, cluster parameter group and writer endpoint output. No live cluster was created. |

AWS rejected seven days of backup retention on the course Free plan. Both successful RDS runs used one day. PostgreSQL cleanup finished before MySQL started. Terraform removed 28 resources per run, including the temporary SQL runner and its network. After each run the Terraform state was empty. AWS checks confirmed that the test DB, snapshots, recovery points and managed secret were gone.

The AWS catalog listed the provisioned Aurora pair `16.16` and `db.t4g.medium` in Stockholm. The course Free plan supports Aurora PostgreSQL Serverless through Express configuration. This module creates a provisioned writer and a custom cluster parameter group. The Aurora deployment and SQL checks therefore remain open. See [AWS Aurora Free Tier](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/aurora-free-tier.html).

## Run in AWS

The root lab uses one day of backup retention by default. The reusable module keeps a seven-day default when a caller does not set it. Leave `allowed_cidrs` empty until you have a client in a network that can reach the private subnets. Then add only the CIDR that the client needs.

With your course AWS profile active, check the plan before creating anything. Use local state or configure the optional remote backend below.

```sh
terraform init
terraform plan -out=lesson-db.tfplan
terraform apply lesson-db.tfplan
terraform output
```

The root outputs include the database hostname and port. Connect from a client that can reach the VPC and use the AWS RDS CA bundle to check the endpoint hostname. Keep the master password in Secrets Manager. For a disposable lab, confirm the destroy plan and remove the resources when you finish.

```sh
terraform plan -destroy -out=lesson-db-cleanup.tfplan
terraform apply lesson-db-cleanup.tfplan
terraform state list
```

## Call the module from another project

```hcl
module "rds" {
  source        = "./modules/rds"
  name          = "myapp-db"
  vpc_id        = module.vpc.vpc_id
  subnet_ids    = module.vpc.private_subnet_ids
  allowed_cidrs = ["10.0.4.0/24"]
  use_aurora    = false
  engine        = "postgres"
  multi_az      = false
}
```

Use private subnets in at least two Availability Zones. The Security Group allows TCP on port 5432 for PostgreSQL or 3306 for MySQL from the listed networks. RDS manages the master password in Secrets Manager. The outputs give the host, port, database name and Security Group ID. For Aurora, the host is the cluster writer endpoint.

| Module input | Type | Default or required value |
| --- | --- | --- |
| `name` | string | `lesson-db-module`. Prefix for DB resources. |
| `vpc_id` | string | Required. VPC that owns the subnets. |
| `subnet_ids` | list(string) | Required. At least two private subnets in different zones. |
| `allowed_cidrs` | set(string) | Empty. Add the IPv4 networks that can connect. |
| `use_aurora` | bool | `false`. Set to `true` for Aurora PostgreSQL. |
| `engine` | string | `postgres`. Standard RDS also accepts `mysql`. |
| `engine_version` | string | `null`. Selects PostgreSQL 16 or MySQL 8.4. |
| `instance_class` | string | `null`. Uses the class in the mode table. |
| `allocated_storage` | number | 20 GiB for standard RDS. |
| `db_name` | string | `app`. Initial database name. |
| `username` | string | `dbadmin`. Master username. |
| `multi_az` | bool | `false`. Standby option for standard RDS. |
| `aurora_replica_count` | number | `0`. Number of optional Aurora readers. |
| `backup_retention_period` | number | 7 days. |
| `skip_final_snapshot` | bool | `false`. Set to `true` only for disposable data. |
| `parameters` | map(object) | Empty. Set parameter overrides with `value` and optional `apply_method`. |

The PostgreSQL defaults set `max_connections`, `log_statement` and `work_mem`. The MySQL defaults set `max_connections`, `general_log` and `sort_buffer_size`. Standard RDS uses a DB parameter group. Aurora uses a cluster parameter group for the PostgreSQL settings shared by its instances.

## Optional AWS backend

Create the state bucket and lock table first with `modules/s3-backend` from a separate Terraform root or working directory. Supply `bucket_name` and `table_name`. Use a fresh bucket name, `lesson-db-module-locks` for the table and the same AWS region for both. Keep the bootstrap state separate. This course layout uses DynamoDB locking, which HashiCorp deprecates in the S3 backend.

Copy `backend.tf.example` to `backend.tf` and `backend.hcl.example` to `backend.hcl`. Set the actual bucket, region and table in `backend.hcl`. Run `terraform init -backend-config=backend.hcl` from the main folder for fresh state. To move existing local state, use `terraform init -migrate-state -backend-config=backend.hcl` and review the migration prompt. Check the engine and instance class in the chosen region before any apply.

For a disposable AWS lab, set `skip_final_snapshot = true` before creating the database if the cleanup should leave no final snapshot. After testing, destroy the database and network first. Remove the separate backend resources only after confirming the lab state has no managed resources.
