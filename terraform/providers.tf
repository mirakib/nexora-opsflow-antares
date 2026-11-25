# D3-03.1 - Every resource automatically gets the required tags (AWS Usage Guidelines 5.2, 6.2; Handbook 8.4)
provider "aws" {
  region  = var.region
  profile = var.aws_profile # engineer's own CLI profile on the workstation (Guidelines 2.2)
  default_tags {
    tags = local.required_tags
  }
}
