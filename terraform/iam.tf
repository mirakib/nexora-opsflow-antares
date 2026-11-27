# D3-03.4 - The server's identity. No access keys on the server (Handbook 5.2).
# Every IAM role and user needs the academy permissions boundary and the TeamName tag (Guidelines 5.3).
data "aws_caller_identity" "current" {}

locals {
  permissions_boundary_arn = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:policy/${var.permissions_boundary_name}"
  iam_tags                 = { TeamName = var.team }
}

data "aws_iam_policy_document" "ec2_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "prod_instance" {
  name                 = "${local.prefix}-instance-role"
  assume_role_policy   = data.aws_iam_policy_document.ec2_trust.json
  permissions_boundary = local.permissions_boundary_arn
  tags                 = local.iam_tags
}

data "aws_iam_policy_document" "prod_instance" {
  statement {
    sid       = "EcrLogin"
    actions   = ["ecr:GetAuthorizationToken"] # AWS does not allow scoping this one to a repository
    resources = ["*"]
  }
  statement {
    sid       = "PullOnlyOurTwoRepositories"
    actions   = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:BatchCheckLayerAvailability"]
    resources = [aws_ecr_repository.frontend.arn, aws_ecr_repository.backend.arn]
  }
  statement {
    sid       = "WriteOnlyTheBackendLogGroup"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogStreams"]
    resources = ["${aws_cloudwatch_log_group.backend.arn}:*"]
  }
  # D5-03.2 (#657656) - MySQL backup CronJob (upload) and restore Job (download), DR-5
  statement {
    sid       = "ListBackupFolder"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.backup.arn]
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["mysql/*"]
    }
  }
  statement {
    sid       = "ReadWriteBackupObjects"
    actions   = ["s3:PutObject", "s3:GetObject"]
    resources = ["${aws_s3_bucket.backup.arn}/mysql/*"]
  }
}

resource "aws_iam_role_policy" "prod_instance" {
  name   = "${local.prefix}-instance-policy"
  role   = aws_iam_role.prod_instance.id
  policy = data.aws_iam_policy_document.prod_instance.json
}

resource "aws_iam_instance_profile" "prod" {
  name = "${local.prefix}-instance-profile"
  role = aws_iam_role.prod_instance.name
  tags = local.iam_tags
}

# D3-05.2 - CI user for Jenkins, named nexora-<team>-ci (Guidelines 2.3, 5.1). Jenkins runs OUTSIDE AWS
# (in the DEV VM), so it needs an access key. The key is created in the console and stored ONLY in the
# Jenkins credential store (Handbook 5.2) - never in Terraform code, state or outputs.
# It can push/pull our two repositories, nothing else.
resource "aws_iam_user" "jenkins" {
  name                 = "nexora-${var.team}-ci"
  permissions_boundary = local.permissions_boundary_arn
  tags                 = local.iam_tags
}

data "aws_iam_policy_document" "jenkins" {
  statement {
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }
  statement {
    actions = [
      "ecr:BatchCheckLayerAvailability", "ecr:InitiateLayerUpload", "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload", "ecr:PutImage", "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer", "ecr:DescribeImages"
    ]
    resources = [aws_ecr_repository.frontend.arn, aws_ecr_repository.backend.arn]
  }
}

resource "aws_iam_user_policy" "jenkins" {
  name   = "nexora-${var.team}-ci-ecr-push"
  user   = aws_iam_user.jenkins.name
  policy = data.aws_iam_policy_document.jenkins.json
}

# D3-05.2 - Access key for the CI user, created by Terraform (AWS Usage Guidelines 1.4, 2.3).
# The secret lives only in the private local state and in the Jenkins credential store (ID aws-jenkins).
resource "aws_iam_access_key" "ci" {
  user = aws_iam_user.jenkins.name
}