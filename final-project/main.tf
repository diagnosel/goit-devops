provider "aws" {
  region              = "eu-north-1"
  allowed_account_ids = [var.aws_account_id]

  default_tags {
    tags = { Project = "final-project", Purpose = "course-lab" }
  }
}

locals {
  cluster_name = "final-project-eks"
}

module "vpc" {
  source             = "./modules/vpc"
  vpc_cidr_block     = "10.0.0.0/16"
  public_subnets     = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
  private_subnets    = ["10.0.4.0/24", "10.0.5.0/24", "10.0.6.0/24"]
  availability_zones = ["eu-north-1a", "eu-north-1b", "eu-north-1c"]
  vpc_name           = "final-project-vpc"
  cluster_name       = local.cluster_name
}

module "ecr" {
  source       = "./modules/ecr"
  ecr_name     = "final-project-django"
  scan_on_push = true
}

module "eks" {
  source              = "./modules/eks"
  cluster_name        = local.cluster_name
  kubernetes_version  = var.kubernetes_version
  private_subnet_ids  = module.vpc.private_subnet_ids
  aws_account_id      = var.aws_account_id
  admin_principal_arn = var.admin_principal_arn
  admin_cidrs         = var.admin_cidrs
  ecr_repository_arn  = module.ecr.repository_arn

  # Nodes need the NAT route before they can download images and join EKS.
  depends_on = [module.vpc]
}

module "rds" {
  source                  = "./modules/rds"
  name                    = "final-project-db"
  vpc_id                  = module.vpc.vpc_id
  subnet_ids              = module.vpc.private_subnet_ids
  db_name                 = "course_db"
  backup_retention_period = 1
  skip_final_snapshot     = true
}

resource "aws_vpc_security_group_ingress_rule" "rds_from_eks" {
  security_group_id            = module.rds.security_group_id
  referenced_security_group_id = module.eks.cluster_security_group_id
  ip_protocol                  = "tcp"
  from_port                    = module.rds.port
  to_port                      = module.rds.port
}
