# D5-03.2 (#657656) - Off-instance MySQL backups (DR-5). The PROD instance role may only write and read here.
# Bucket name: Guidelines naming table nexora-<team>-prod-<resource>, plus the team suffix for global uniqueness.
resource "aws_s3_bucket" "backup" {
  bucket        = "nexora-${var.team}-prod-backup-a0cd33"
  force_destroy = true # clean-up day: terraform destroy also removes the backup objects (Guidelines 4.4)
  tags          = { Name = "nexora-${var.team}-prod-backup-a0cd33" }
}

# The dumps contain customer data: encrypted at rest
resource "aws_s3_bucket_server_side_encryption_configuration" "backup" {
  bucket = aws_s3_bucket.backup.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Never public
resource "aws_s3_bucket_public_access_block" "backup" {
  bucket                  = aws_s3_bucket.backup.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

# Only HTTPS access to the bucket
data "aws_iam_policy_document" "backup_tls_only" {
  statement {
    sid       = "DenyInsecureTransport"
    effect    = "Deny"
    actions   = ["s3:*"]
    resources = [aws_s3_bucket.backup.arn, "${aws_s3_bucket.backup.arn}/*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "backup" {
  bucket     = aws_s3_bucket.backup.id
  policy     = data.aws_iam_policy_document.backup_tls_only.json
  depends_on = [aws_s3_bucket_public_access_block.backup]
}

# Keep 7 days of backups (DR-5): enough for the engagement, nothing grows forever
resource "aws_s3_bucket_lifecycle_configuration" "backup" {
  bucket = aws_s3_bucket.backup.id
  rule {
    id     = "expire-mysql-backups"
    status = "Enabled"
    filter {
      prefix = "mysql/"
    }
    expiration {
      days = 7
    }
  }
}

output "backup_bucket" { value = aws_s3_bucket.backup.bucket }
