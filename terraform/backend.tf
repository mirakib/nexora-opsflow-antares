# AP #657788 (Review #657787) - Remote state in S3 (bucket created by s3-state.tf).
# No "profile" here: the backend uses the engineer's own AWS_PROFILE (Guidelines 2.2).
terraform {
  backend "s3" {
    bucket       = "nexora-antares-tfstate-a0cd33"
    key          = "prod/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true # S3 native state lock (Terraform >= 1.10), no DynamoDB table
  }
}
