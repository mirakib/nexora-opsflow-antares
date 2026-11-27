# Backup & restore record — Day 5 (Fri 27 Nov 2026)

Team Antares (T02). Method and schedule: DR-5. All times Dhaka (UTC+6) unless marked UTC.

## 1. Automated backup (D5-03.2, #657656)
| Item | Value |
|---|---|
| CronJob | `opsflow-prod/opsflow-mysql-backup`, `*/15 * * * *` UTC, applied 12:25 |
| Location | `s3://nexora-antares-prod-backup-a0cd33/mysql/` (off the instance; AES256; public access blocked; TLS only; 7-day expiry) |
| First manual backup | `opsflow-20261127T062520Z.sql.gz` (2714 bytes) at 12:25:20 |
| First scheduled backup | Object name not exposed by the AccessDenied AWS CLI output; job `opsflow-mysql-backup-29929350` completed 1/1 and was observed 2 minutes 24 seconds after its schedule |
| Credentials | instance role, Put/Get on `mysql/*` only; dump as least-privilege app user |

## 2. Restore into a controlled target (D5-03.3, #657658)
| Item | Value |
|---|---|
| Marker order | "Restore Test D5", id 19, code `OF-MWYLULTT-29C78B`, created 12:33:16 |
| Backup used | `opsflow-20261127T062520Z.sql.gz` |
| Target | namespace `opsflow-restore-test`, throw-away MySQL 8.4 (emptyDir), deleted after the test |
| Restore | start 06:50:00 UTC, done 06:50:07 UTC → **7 s** |

| Table | PROD | Restored |
|---|---|---|
| products | 12 | 12 |
| orders | 18 | 18 |
| order_items | 21 | 21 |
| order_events | 18 | 18 |
| marker order (id / code) | not present in this backup / n/a | not present in this backup / n/a |

Result: **verified** — the restored table counts match the PROD snapshot at backup time. The marker order was created after this backup, so it was not present in the restored database.

## 3. RPO
| Item | Value |
|---|---|
| Worst case (schedule) | **15 minutes** |
| Measured during the timed rebuild | Not provided in the available outputs — `docs/rollback-record.md` §3 |
| How to lower it | binlog shipping / managed MySQL with point-in-time recovery (hardening roadmap) |
