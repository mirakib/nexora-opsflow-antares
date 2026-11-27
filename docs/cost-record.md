# AWS cost record — Team Antares (T02)

Budget: **$10 for the whole engagement** (Tue 24 Nov 14:00 to clean-up by Tue 1 Dec 12:00), region `us-east-1`.
Template: AWS Usage Guidelines, Appendix B. Updated every working day (Guidelines §7.4).

Prices are on-demand Linux prices for us-east-1 from the AWS Usage Guidelines §7.2 (checked against the AWS pricing pages on 25 Nov 2026).
Until Billing shows data for the `Team = t02-antares` tag (it can lag up to 24 hours), spend is **estimated** from what is running × hourly price.

## Running resources

| Resource | Type / size | Price | Since (UTC) | Notes |
|---|---|---|---|---|
| EC2 instance `nexora-antares-prod-k3s` | t3.medium (2 vCPU, 4 GiB), standard CPU credits | $0.0416 / hour | 26 Nov 06:42 | `i-0b2fabae06e222751`; replaced the first instance (25 Nov 11:33 – 26 Nov 06:42) to apply new user data. Sizing in DR-1 §5 |
| EBS volume (root) | gp3, 30 GB, encrypted | $0.08 / GB-month = about $0.0033 / hour | 25 Nov 11:33 | Charged also while the instance is stopped |
| Elastic IP | 1 public IPv4 | $0.005 / hour | 25 Nov 11:33 | Charged while it exists; released at clean-up |
| ECR | 2 repositories, lifecycle policy (untagged > 1 day expire, keep 20) | $0.10 / GB-month | 25 Nov 11:33 | Cents |
| CloudWatch | 1 log group (3-day retention), 2 alarms | $0.10 / alarm-month; logs about $0.50 / GB ingested | 25 Nov 11:33 | Cents; backend logs shipped since 26 Nov |
| S3 bucket `nexora-antares-tfstate-a0cd33` | Terraform state, versioned (last 10 versions) | $0.023 / GB-month + requests | 26 Nov 14:20 | < $0.01 (state ≈ 65 KB); AP #657788 |
| S3 bucket `nexora-antares-prod-backup-a0cd33` | MySQL backups, 7-day expiry | Storage and request charges; review in Billing | 27 Nov | Restore verified from off-instance backup |
| VPC, subnet, IGW, route table, security group, IAM | — | free | 25 Nov 11:33 | — |

**Running cost ≈ $0.050 / hour ≈ $1.20 / day** while the instance runs; ≈ $0.008 / hour while it is stopped (EBS + EIP).

## Daily log

| Date | Spend to date | Forecast to 1 Dec | Changes and actions | By |
|---|---|---|---|---|
| Wed 25 Nov | ≈ $0.03 (estimate: about 0.5 h of the resources above; Billing data not yet available) | ≈ $7.30 if running non-stop until Tue 1 Dec 12:00 (≈ 146 h × $0.05); ≈ $5.50 if stopped over the weekend after the freeze | PROD created by Terraform at 11:33 UTC (21 resources). Reboot test done. Decision: stop the instance overnight only if the runbook brings it back by itself (reboot test: 54 s). | Sujoy |
| Thu 26 Nov | ≈ $1.40 estimated (≈ 28 h × $0.05 since 25 Nov 11:33). Billing, Team tag (lags up to 24 h): $0.28 (25 Nov $0.27, 26 Nov $0.01 so far) | ≈ $7.20 if running non-stop until Tue 1 Dec 12:00; ≈ $4.60 if stopped over the weekend after the freeze | PROD instance replaced (`terraform apply -replace`, 1 add / 3 change / 1 destroy) for per-engineer SSH keys and the `jenkins-tunnel` user (DR-3). Release v1.0.0 deployed. CloudWatch log shipping started. S3 state bucket added (5 resources). Within budget | Sujoy |
| Fri 27 Nov | Billing and running-hour estimate pending verification | Pending actual spend and remaining running/stopped hours | PROD rebuilt in the existing VPC; backup bucket and SNS notifications added | Sujoy |
| Mon 30 Nov | | | | |
| Tue 1 Dec (final) | | | Final spend after clean-up; confirm a Team-tag search shows nothing left | |

## Day 5 forecast and clean-up plan (#658226)

Use Team-tagged Billing data and record the report date. Estimate unposted compute, EBS and IPv4 costs using actual running and stopped hours. For the forecast, add remaining running hours at the existing estimate of $0.050 per hour and stopped hours at $0.008 per hour, plus remaining storage, request and monitoring charges. Confirm the figures before submitting the release declaration.

On the authorized clean-up day, Sujoy executes and a second engineer checks:

1. Confirm review sign-off and backup retention requirements. Coordinate a pause on Terraform operations.
2. Resolve any state backend access errors. Take a private state backup and migrate remote state to a protected local backend. Verify the migrated state can be read before removing the remote bucket.
3. Generate and review the Terraform destroy plan, including EC2, EBS, EIP, VPC, IAM, ECR, CloudWatch, SNS and both S3 buckets.
4. Apply the reviewed destroy plan after team approval. If the state bucket is blocked by versions or delete markers, verify the migrated state and bucket ownership before clearing those objects and retrying.
5. Check the Team-tagged inventory and service consoles for leftovers. Record final charges once Billing has posted them, and dispose of private state copies according to the team's retention requirements.
