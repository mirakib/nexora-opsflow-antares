# D3-03.1 - Pin tool versions so every engineer gets the same behaviour
terraform {
  required_version = ">= 1.10" # 1.10+: S3 backend locks with use_lockfile (no DynamoDB table)
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0, < 7.0"
    }
  }
}
