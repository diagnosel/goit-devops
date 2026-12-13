terraform {
  backend "s3" {
    bucket         = "" # Supply the unique bucket through backend.hcl during init.
    key            = "lesson-8-9/terraform.tfstate"
    region         = "eu-north-1"
    dynamodb_table = "lesson-8-9-locks"
    encrypt        = true
  }
}
