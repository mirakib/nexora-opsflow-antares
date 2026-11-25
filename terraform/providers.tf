# D3-03.1 - Every resource automatically gets the required tags (Handbook 8.4)
provider "aws" {
  region = var.region
  default_tags {
    tags = var.required_tags
  }
}
