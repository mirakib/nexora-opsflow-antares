# D3-03.4 - The server's identity. No access keys on the server (Handbook 5.2).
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
  name               = "${local.prefix}-instance-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_trust.json
}

data "aws_iam_policy_document" "prod_instance" {
  statement {
    sid       = "EcrLogin"
    actions   = ["ecr:GetAuthorizationToken"]   # AWS does not allow scoping this one to a repository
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
}

resource "aws_iam_role_policy" "prod_instance" {
  name   = "${local.prefix}-instance-policy"
  role   = aws_iam_role.prod_instance.id
  policy = data.aws_iam_policy_document.prod_instance.json
}

resource "aws_iam_instance_profile" "prod" {
  name = "${local.prefix}-instance-profile"
  role = aws_iam_role.prod_instance.name
}

# D3-05.2 - Identity for Jenkins. Jenkins runs OUTSIDE AWS (in the DEV VM), so it needs an access key.
# That key is stored ONLY in the Jenkins credential store (Handbook 5.2). It can push/pull our two repos, nothing else.
# If the AWS Usage Guidelines forbid IAM users, remove this block and record what you use instead.
resource "aws_iam_user" "jenkins" {
  name = "${local.prefix}-jenkins"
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
  name   = "${local.prefix}-jenkins-ecr"
  user   = aws_iam_user.jenkins.name
  policy = data.aws_iam_policy_document.jenkins.json
}
# The access KEY for this user is created by hand in the AWS console (Step 17), so it never lands in Terraform state.
