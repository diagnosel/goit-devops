terraform {
  backend "s3" {
    key            = "final-project/infra.tfstate"
    region         = "eu-north-1"
    dynamodb_table = "final-project-locks"
    encrypt        = true
  }
}
