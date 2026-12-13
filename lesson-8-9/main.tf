provider "aws" {
  region              = "eu-north-1"
  allowed_account_ids = [var.aws_account_id]

  default_tags {
    tags = { Project = "lesson-8-9", Purpose = "course-lab" }
  }
}

locals {
  cluster_name = "lesson-8-9-eks"
}

module "s3_backend" {
  source      = "./modules/s3-backend"
  bucket_name = var.state_bucket_name
  table_name  = "lesson-8-9-locks"
}

module "vpc" {
  source             = "./modules/vpc"
  vpc_cidr_block     = "10.0.0.0/16"
  public_subnets     = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
  private_subnets    = ["10.0.4.0/24", "10.0.5.0/24", "10.0.6.0/24"]
  availability_zones = ["eu-north-1a", "eu-north-1b", "eu-north-1c"]
  vpc_name           = "lesson-8-9-vpc"
  cluster_name       = local.cluster_name
}

module "ecr" {
  source       = "./modules/ecr"
  ecr_name     = "lesson-8-9-django"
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
