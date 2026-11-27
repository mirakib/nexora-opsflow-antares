# DR-5 — MySQL backup method, schedule and storage location

| | |
|---|---|
| **Status** | **Accepted** (Fri 27 Nov 2026) |
| **Team** | Antares (T02) |
| **Redmine** | refs #657655 (story #657670), implementation #657656, restore test #657658 |
| **Related** | DR-1 (local-path on EBS), DR-3 (no Secrets/CronJobs for Jenkins), `k8s/prod-bootstrap/20-mysql-backup.yaml`, `scripts/mysql-backup.sh`, `terraform/s3-backup.tf` |

## 1. Context
PROD MySQL 8.4 runs as a single StatefulSet pod. Its data is on a `local-path` volume, i.e. on the instance's EBS root volume
(DR-1, assumptions A-21). If the instance or its volume is lost, the data is lost. Handbook 3.6 requires backups **kept off
the instance**, a restore into a controlled target with verified records, and a stated RPO. Budget $10; no managed database.

## 2. Options considered
| Option | For | Against |
|---|---|---|
| **(a) `mysqldump --single-transaction` in a Kubernetes CronJob → S3 (instance role)** | Logical, consistent, no locks; restorable into any MySQL; rows can be checked before a restore; cents per month; no keys | RPO = schedule interval; restore time grows with data size |
| (b) EBS snapshots (Data Lifecycle Manager) | Whole volume, managed | Crash-consistent only; restore = new volume + node rebuild; no record-level check; snapshot of the root volume includes the OS |
| (c) Binary-log shipping / point-in-time recovery | RPO of seconds | Complex to run and test in one day; still needs (a) as the base |
| (d) Dump copied to a team workstation | No AWS cost | Nothing in AWS may push to the office (Guidelines 8.2); depends on a PC being on |

## 3. Decision
**(a).**
- **What:** database `opsflow` (products, orders, order_items, order_events), `mysqldump --single-transaction --no-tablespaces --skip-triggers --set-gtid-purged=OFF`, gzip, checked with `gzip -t`.
- **Who:** the least-privilege app user `opsflow_app` (read only is enough); password from Secret `opsflow-db-app`, passed as `MYSQL_PWD`, never on a command line.
- **Schedule:** every **15 minutes** (`*/15 * * * *`, UTC), `concurrencyPolicy: Forbid`. On-demand: `scripts/mysql-backup.sh now`.
- **Where:** `s3://nexora-antares-prod-backup-a0cd33/mysql/opsflow-<UTC timestamp>.sql.gz`, AES256, public access blocked, HTTPS only, **expire after 7 days**.
- **Credentials:** the instance role may `PutObject`/`GetObject` on `mysql/*` and list that prefix. **No delete**: a compromised pod cannot remove backups.
- **Restore:** `scripts/mysql-backup.sh restore <namespace> <file>` (download with the instance role, `mysql` as root of the target).
  Tested into the controlled target namespace `opsflow-restore-test` (#657658) and in the timed rebuild (#658173).
- **Applied by:** an engineer, once, as part of the PROD bootstrap (`scripts/prod-bootstrap.sh`, runbook §5/§9). Jenkins cannot create CronJobs or read Secrets (DR-3).

## 4. Consequences
+ Backups survive the loss of the instance, the volume and the cluster.
+ **RPO ≤ 15 minutes** (measured values in `docs/backup-restore-record.md` and `docs/resilience-test-results.md`).
+ Restore can be tested at any time without touching PROD (separate namespace).
− Writes in the last ≤ 15 minutes before a failure are lost; lower RPO needs binlog shipping (hardening roadmap).
− Backups are in the same region; cross-region replication is in the hardening roadmap.
− The CronJob is lost with the cluster and re-applied by the bootstrap (runbook §9).

## 5. Evidence (27 Nov 2026)
- First manual and scheduled backups in S3 (`d5-03.2-*.txt`), restore into `opsflow-restore-test` with identical row counts and the marker order (`d5-03.3-*.txt`).
- Timed rebuild: PROD restored from S3 (`docs/rollback-record.md` §3).
