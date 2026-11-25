output "prod_public_ip" { value = aws_eip.prod.public_ip }
output "instance_id" { value = aws_instance.prod.id }
output "security_group_id" { value = aws_security_group.prod.id }
output "ecr_frontend_url" { value = aws_ecr_repository.frontend.repository_url }
output "ecr_backend_url" { value = aws_ecr_repository.backend.repository_url }
output "ssh_admin" { value = "ssh -i ~/.ssh/nexora-antares-prod ubuntu@${aws_eip.prod.public_ip}" }
output "opsflow_url" { value = "http://${aws_eip.prod.public_ip}:30080" }
output "ci_access_key_id" {
  value = aws_iam_access_key.ci.id
}
output "ci_secret_access_key" {
  value     = aws_iam_access_key.ci.secret
  sensitive = true # never printed by plan/apply/output (Guidelines 2.3)
}