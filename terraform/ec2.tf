# D3-04.1 - One Ubuntu 22.04 x86 server: same OS and CPU architecture as DEV (Handbook 3.8)
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical, the publisher of Ubuntu
  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd*/ubuntu-jammy-22.04-amd64-server-*"]
  }
}

resource "aws_key_pair" "admin" {
  key_name   = "${local.prefix}-admin-key"
  public_key = var.admin_public_key
}

resource "aws_instance" "prod" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.prod.id]
  iam_instance_profile   = aws_iam_instance_profile.prod.name
  key_name               = aws_key_pair.admin.key_name

  # Standard CPU credits: unlimited mode can add charges (Guidelines 4.3)
  credit_specification {
    cpu_credits = "standard"
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_gb # MySQL data (K3s local-path) will live on this EBS volume; max 50 GiB
    encrypted             = true
    delete_on_termination = true # terraform destroy leaves no orphan volume (Guidelines 4.4)
    tags                  = merge(local.required_tags, { Name = "${local.prefix}-root-volume" })
  }

  metadata_options {
    http_tokens                 = "required" # IMDSv2 only (safer instance metadata)
    http_put_response_hop_limit = 2
  }

  # replace(): the repository is checked out on Windows; the script must reach Linux with LF endings
  user_data = replace(templatefile("${path.module}/user_data.sh.tftpl", {
    k3s_version               = var.k3s_version
    ecr_cp_version            = var.ecr_credential_provider_version
    jenkins_tunnel_public_key = var.jenkins_tunnel_public_key
    extra_admin_public_keys   = var.extra_admin_public_keys
    log_group                 = aws_cloudwatch_log_group.backend.name
  }), "\r\n", "\n")

  # Never replace the PROD server (and its data) just because a newer AMI or script exists
  lifecycle {
    ignore_changes = [ami, user_data]
  }

  tags = { Name = "${local.prefix}-k3s" }
}

# A fixed public IP: it stays the same when the server is stopped and started
resource "aws_eip" "prod" {
  instance = aws_instance.prod.id
  domain   = "vpc"
  tags     = { Name = "${local.prefix}-eip" }
}
