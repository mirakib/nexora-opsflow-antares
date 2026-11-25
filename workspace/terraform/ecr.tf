# D3-05.1 - Private image repositories named per Appendix A, with a lifecycle policy
resource "aws_ecr_repository" "frontend" {
  name                 = "opsflow-${var.team}-frontend"
  image_tag_mutability = "MUTABLE"   # we deploy by digest, so tags are labels for humans (DR-2)
  force_delete         = true        # allows `terraform destroy` during clean-up (Handbook 5.5)
}

resource "aws_ecr_repository" "backend" {
  name                 = "opsflow-${var.team}-backend"
  image_tag_mutability = "MUTABLE"
  force_delete         = true
}

locals {
  ecr_lifecycle = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Remove untagged images after 1 day"
        selection    = { tagStatus = "untagged", countType = "sinceImagePushed", countUnit = "days", countNumber = 1 }
        action       = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Keep only the newest 20 images"
        selection    = { tagStatus = "any", countType = "imageCountMoreThan", countNumber = 20 }
        action       = { type = "expire" }
      }
    ]
  })
}

resource "aws_ecr_lifecycle_policy" "frontend" {
  repository = aws_ecr_repository.frontend.name
  policy     = local.ecr_lifecycle
}

resource "aws_ecr_lifecycle_policy" "backend" {
  repository = aws_ecr_repository.backend.name
  policy     = local.ecr_lifecycle
}
