# D3-03.3 - Inbound traffic ONLY from approved ranges, ONLY on these ports (Handbook 5.3):
#   22    SSH (admin, and the Jenkins tunnel on Day 4)
#   30080 OpsFlow web entry point (NodePort, DR-1)
#   30091 backend metrics, 30092 kube-state-metrics (for the team Prometheus on Day 4, DR-4)
# NOT opened: 6443 (Kubernetes API) and 3306 (MySQL).
locals {
  ingress_ports = {
    ssh             = 22
    opsflow-http    = 30080
    backend-metrics = 30091
    kube-state      = 30092
    node-exporter   = 30093
  }
}

resource "aws_security_group" "prod" {
  name        = "${local.prefix}-sg"
  description = "OpsFlow PROD - approved ranges only (Handbook 5.3)"
  vpc_id      = aws_vpc.main.id

  dynamic "ingress" {
    for_each = local.ingress_ports
    content {
      description = ingress.key
      from_port   = ingress.value
      to_port     = ingress.value
      protocol    = "tcp"
      cidr_blocks = var.approved_cidrs
    }
  }

  egress {
    description = "Outbound: ECR, CloudWatch, OS packages"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${local.prefix}-sg" }
}
