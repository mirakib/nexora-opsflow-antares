# D3-03.1 - Inputs. Real values live in terraform.tfvars (NOT in Git).
variable "region" {
  type = string
}
variable "team" {
  type    = string
  default = "antares"
}
variable "vpc_cidr" {                   # Team Access Sheet
  type = string
}
variable "public_subnet_cidr" {         # must be inside vpc_cidr
  type = string
}
variable "availability_zone" {         # e.g. ap-southeast-1a
  type = string
}
variable "approved_cidrs" {            # Team Access Sheet - the ONLY sources allowed in
  type = list(string)
  validation {
    condition     = length(var.approved_cidrs) > 0 && !contains(var.approved_cidrs, "0.0.0.0/0")
    error_message = "approved_cidrs must be set and must not contain 0.0.0.0/0 (Handbook 5.3)."
  }
}
variable "required_tags" {             # AWS Usage Guidelines
  type = map(string)
}
variable "instance_type" {
  type    = string
  default = "t3.medium"
}
variable "root_volume_gb" {
  type    = number
  default = 30
}
variable "admin_public_key" {          # your SSH public key
  type = string
}
variable "jenkins_tunnel_public_key" { # public key Jenkins will use on Day 4 (DR-3)
  type = string
}
variable "k3s_version" {               # same version as DEV (DR-1)
  type    = string
  default = "v1.37.2+k3s1"
}
variable "ecr_credential_provider_version" {
  type    = string
  default = "v1.31.0"
}
variable "log_retention_days" {        # short retention for the Day 4 log group
  type    = number
  default = 3
}

locals {
  prefix = "nexora-${var.team}-prod"   # Appendix A: nexora-<team>-prod-<resource>
}
