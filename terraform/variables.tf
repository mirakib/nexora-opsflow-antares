# D3-03.1 - Inputs. Real values live in terraform.tfvars (NOT in Git).
variable "region" { # T02 Antares: us-east-1 (Guidelines 3.1)
  type = string
}
variable "aws_profile" { # AWS CLI profile holding the engineer's own key (Guidelines 2.2)
  type    = string
  default = "nexora"
}
variable "team" { # lower-case team name used in resource names and the TeamName tag
  type    = string
  default = "antares"
}
variable "team_tag" { # value of the enforced Team tag (Guidelines 5.2)
  type    = string
  default = "t02-antares"
}
variable "owner" { # Owner tag: engineer responsible for the resources (Guidelines 5.2)
  type = string
}
variable "permissions_boundary_name" { # required on every IAM role and user (Guidelines 5.3)
  type    = string
  default = "BJIT-ACADEMY-YSD6-DEVOPS-CLOUD-TEAM-BOUNDARY"
}
variable "vpc_cidr" { # Team Access Sheet
  type = string
}
variable "public_subnet_cidr" { # must be inside vpc_cidr
  type = string
}
variable "availability_zone" { # e.g. ap-southeast-1a
  type = string
}
variable "approved_cidrs" { # Team Access Sheet - the ONLY sources allowed in
  type = list(string)
  validation {
    condition     = length(var.approved_cidrs) > 0 && !contains(var.approved_cidrs, "0.0.0.0/0")
    error_message = "approved_cidrs must be set and must not contain 0.0.0.0/0 (Handbook 5.3)."
  }
}
variable "instance_type" {
  type    = string
  default = "t3.medium"
}
variable "root_volume_gb" {
  type    = number
  default = 30
}
variable "admin_public_key" { # your SSH public key
  type = string
}
variable "jenkins_tunnel_public_key" { # Day 4 (DR-3): Jenkins' key for the SSH tunnel. Empty = no tunnel user yet.
  type    = string
  default = ""
}
variable "extra_admin_public_keys" { # one SSH public key per additional engineer - never a shared key (Guidelines 9.1)
  type    = list(string)
  default = []
}

variable "k3s_version" { # same version as DEV (DR-1)
  type    = string
  default = "v1.37.2+k3s1"
}
variable "ecr_credential_provider_version" {
  type    = string
  default = "v1.31.0"
}
variable "log_retention_days" { # short retention for the Day 4 log group
  type    = number
  default = 3
}

locals {
  prefix = "nexora-${var.team}-prod" # Appendix A: nexora-<team>-prod-<resource>

  # Required tags on every resource (Guidelines 5.2, 6.2)
  required_tags = {
    Team        = var.team_tag
    Project     = "nexora-opsflow"
    Environment = "prod"
    Owner       = var.owner
    ManagedBy   = "terraform"
  }
}

variable "alert_emails" { # D5 - who gets CloudWatch alarm e-mails; set in terraform.tfvars (git-ignored), not in Git
  type    = list(string)
  default = []
}
