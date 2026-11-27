# Production Hardening Roadmap — OpsFlow v1.0, Team Antares (T02)

Version 1, Fri 27 Nov 2026. Inputs: resilience test results (measured RTO/RPO), DR-1…DR-5, architecture diagram v2 (future state).

## 1. Where we are (measured on Day 5)

| Measure                    | Value                                            | Source                         |
| -------------------------- | ------------------------------------------------ | ------------------------------ |
| RTO pod failure            | <s> s                                            | resilience-test-results.md #2  |
| RTO database restart       | <s> s                                            | #4                             |
| RTO instance reboot        | <s> s                                            | #5                             |
| **RTO total loss of PROD** | **<mm:ss>** (Terraform + runbook §9 + restore)   | #6, rollback-record.md §3      |
| **RPO**                    | **≤ 15 min** (backup schedule); measured <mm:ss> | DR-5, backup-restore-record.md |
| Rollback of a bad release  | <mm:ss>, 0 failed requests                       | rollback-record.md §2          |

## 2. Single points of failure

| #   | SPOF                                                                                                  | What fails              | Impact today                                  | Fix in the target design                                                        |
| --- | ----------------------------------------------------------------------------------------------------- | ----------------------- | --------------------------------------------- | ------------------------------------------------------------------------------- |
| 1   | One EC2 instance in one AZ (us-east-1a)                                                               | instance, AZ            | PROD down until recovered/rebuilt (RTO above) | 3 nodes in 3 AZs                                                                |
| 2   | Single K3s server (control plane on the same node)                                                    | K3s datastore           | no scheduling, no deploys                     | K3s HA: 3 servers with embedded etcd                                            |
| 3   | One MySQL pod on a `local-path` volume of the root EBS                                                | pod, volume, instance   | DB down; data since last backup lost          | Amazon RDS for MySQL Multi-AZ (synchronous standby, automatic failover, PITR)   |
| 4   | Entry point = Elastic IP + NodePort on one node                                                       | node                    | no traffic                                    | Application Load Balancer across 3 AZs, health checks                           |
| 5   | Backups in one region, 15-min schedule                                                                | region, last 15 min     | RPO 15 min; region loss = no backup           | RDS PITR (~5 min RPO) + S3 cross-region replication                             |
| 6   | Jenkins and DEV on one workstation                                                                    | Sujoy's PC              | no releases, no rollbacks                     | CI on a managed service or a dedicated CI host; pipeline as code already in Git |
| 7   | Monitoring VM on one workstation, office network only                                                 | Fahim's PC, office link | blind; no alert                               | monitoring on a small dedicated host (or managed Prometheus), outside PROD      |
| 8   | Prometheus alerts only in Alertmanager UI/Grafana (CloudWatch alarms already e-mail the team via SNS) | nobody watching         | late reaction to an app outage                | Alertmanager → Microsoft Teams/e-mail receiver, on-call rota                    |
| 9   | Access only from one office IP                                                                        | office ISP / IP change  | no SSH, no deploys, no scrapes                | AWS SSM Session Manager for admin; second approved range                        |
| 10  | Terraform applied by one person                                                                       | that person             | no infrastructure change                      | state already in S3 with locking; second trained engineer                       |

## 3. Target HA architecture (diagram v2, "future state")

- **Network:** VPC 10.62.0.0/16 across **3 AZs**: 3 public subnets (ALB) and 3 private subnets (nodes, database).
  Nodes reach ECR/S3/CloudWatch through VPC endpoints or one NAT gateway per AZ.
- **Compute:** K3s **HA cluster**, 3 server nodes (t3.medium, embedded etcd) in an Auto Scaling group across 3 AZs.
  Workloads with `topologySpreadConstraints` (one replica per AZ), PodDisruptionBudgets, HorizontalPodAutoscaler.
- **Entry:** Application Load Balancer (HTTPS with ACM certificate) → NodePort/Ingress on all nodes; security group allows the ALB only.
- **Database:** Amazon RDS for MySQL 8.4 **Multi-AZ** (db.t3.small), automated backups 7 days + point-in-time recovery, encryption.
  The app connects with the same least-privilege user (Secrets from AWS Secrets Manager via External Secrets).
- **Backups/DR:** RDS snapshots + logical dumps to S3 with **cross-region replication**; quarterly restore drill.
- **Delivery and monitoring:** same pipeline (digest promotion, approval, DR-3-style private API access via SSM); Prometheus/Grafana
  on a dedicated small instance; Alertmanager → Teams.
- **Expected after:** RTO for a node/AZ loss ≈ 1–2 min (ALB health checks + rescheduling); RTO DB failover ≈ 1–2 min; RPO ≈ 5 min (PITR).

## 4. Estimated monthly cost (us-east-1, on-demand, 730 h/month; prices checked <date> on <source>)

| Item                           | Quantity         | Unit price                   | Monthly            |
| ------------------------------ | ---------------- | ---------------------------- | ------------------ |
| EC2 t3.medium (K3s servers)    | 3                | $0.0416 / h                  | $91.10             |
| EBS gp3 root volumes           | 3 × 30 GB        | $0.08 / GB-month             | $7.20              |
| Application Load Balancer      | 1 + ~1 LCU       | $0.0225 / h + $0.008 / LCU-h | $22.27             |
| NAT gateway (one, shared)      | 1 + ~10 GB       | $0.045 / h + $0.045 / GB     | $33.30             |
| RDS MySQL db.t3.small Multi-AZ | 1                | $0.068 / h                   | $49.64             |
| RDS storage gp2 Multi-AZ       | 20 GB            | $0.23 / GB-month             | $4.60              |
| S3 backups + cross-region copy | ~5 GB            | ~$0.023 / GB + transfer      | ~$1.00             |
| Public IPv4 (NAT, ALB)         | ~4               | $0.005 / h                   | $14.60             |
| CloudWatch alarms, logs        | ~5 alarms, ~1 GB | $0.10 / alarm, $0.50 / GB    | ~$1.00             |
| Monitoring host t3.small       | 1                | $0.0208 / h                  | $15.18             |
| **Total**                      |                  |                              | **≈ $240 / month** |

Today's PROD costs ≈ $36/month (≈ $0.05/h, cost-record.md). HA costs ≈ 6–7× more. The biggest items are compute, the NAT gateway and RDS.
Cheaper variant: 2 AZs, MySQL on K3s with replication instead of RDS (≈ $150/month) — more operational work.

## 5. Prioritised next steps

| Priority | Change                                                                                          | Removes SPOF | Effort |
| -------- | ----------------------------------------------------------------------------------------------- | ------------ | ------ |
| 1        | Alertmanager → Teams receiver; on-call rota                                                     | #8           | hours  |
| 2        | RDS Multi-AZ with PITR (or binlog shipping)                                                     | #3, #5       | days   |
| 3        | ALB + K3s HA across 3 AZs                                                                       | #1, #2, #4   | days   |
| 4        | SSM Session Manager for admin access; second approved range                                     | #9           | hours  |
| 5        | S3 cross-region replication of backups; quarterly restore drill                                 | #5           | hours  |
| 6        | Dedicated CI and monitoring hosts                                                               | #6, #7       | days   |
| 7        | `preStop` hook on nginx/backend for graceful shutdown (if the release probe showed errors); HPA | —            | hours  |
