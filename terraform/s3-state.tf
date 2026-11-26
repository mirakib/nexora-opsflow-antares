# AP #657788 (Review #657787) - Terraform state in S3 instead of one workstation.
# Bucket name from the Guidelines naming table: nexora-<team>-tfstate-<suffix>.
# The backend block in backend.tf points at this bucket (it cannot use variables, so the name is repeated there).
resource "aws_s3_bucket" "tfstate" {
  bucket = "nexora-${var.team}-tfstate-a0cd33"
  tags   = { Name = "nexora-${var.team}-tfstate-a0cd33" }
}

# Every state change is kept: an older version can be restored if the state is damaged
resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  versioning_configuration {
    status = "Enabled"
  }
}

# The state contains resource IDs and the CI secret: encrypted at rest
resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Never public
resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket                  = aws_s3_bucket.tfstate.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

# Keep only the last 10 old state versions, so the bucket does not grow forever
resource "aws_s3_bucket_lifecycle_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  rule {
    id     = "expire-old-state-versions"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration {
      noncurrent_days           = 30
      newer_noncurrent_versions = 10
    }
  }
}
