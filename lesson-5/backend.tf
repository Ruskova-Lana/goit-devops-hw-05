terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # ВАЖЛИВО: при першому запуску цей блок треба закоментувати,
  # бо бакет і таблиця ще не існують (див. README.md).
  backend "s3" {
    bucket         = "goit-devops-lesson-5-tfstate"
    key            = "lesson-5/terraform.tfstate"
    region         = "us-west-2"
    dynamodb_table = "terraform-locks"
    encrypt        = true
  }
}
