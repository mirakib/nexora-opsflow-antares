# Log group for the backend pod logs (shipped by the CloudWatch agent from user_data) - D4-03.2
resource "aws_cloudwatch_log_group" "backend" {
  name              = "/nexora/${var.team}/backend" # Guidelines 5.1: /nexora/<team>/<source>, retention 1-3 days
  retention_in_days = var.log_retention_days
}

# D4-03.3 - If the AWS hardware under the server fails, AWS recovers the instance automatically
resource "aws_cloudwatch_metric_alarm" "auto_recover" {
  alarm_name          = "${local.prefix}-auto-recover"
  alarm_description   = "Recover EC2 when the system status check fails (Handbook 3.6)"
  namespace           = "AWS/EC2"
  metric_name         = "StatusCheckFailed_System"
  dimensions          = { InstanceId = aws_instance.prod.id }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 2
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  alarm_actions       = ["arn:aws:automate:${var.region}:ec2:recover", aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

# Extra alarm (justified): a single node at >80% CPU for 15 minutes means OpsFlow is about to slow down
resource "aws_cloudwatch_metric_alarm" "cpu_high" {
  alarm_name          = "${local.prefix}-cpu-high"
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  dimensions          = { InstanceId = aws_instance.prod.id }
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 3
  threshold           = 80
  comparison_operator = "GreaterThanThreshold"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
}

# D5 - Alarm notifications by e-mail (AWS Usage Guidelines 8.1: SNS topic nexora-<team>-alerts with an e-mail subscription).
# Both alarms send ALARM and OK, so the team hears about the problem and about the recovery.
# Not KMS-encrypted on purpose: CloudWatch cannot publish to a topic encrypted with the AWS-managed SNS key.
resource "aws_sns_topic" "alerts" {
  name = "nexora-${var.team}-alerts"
}

# One subscription per address in var.alert_emails. AWS sends a confirmation e-mail; nothing arrives until it is confirmed.
resource "aws_sns_topic_subscription" "alerts_email" {
  for_each  = toset(var.alert_emails)
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = each.value
}
