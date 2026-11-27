# Resilience test results with measured RTO and RPO — Day 5 (Fri 27 Nov 2026)

Team Antares (T02). PROD = one t3.medium in us-east-1a (Handbook 3.6: resilience on a single node; HA is designed in the roadmap).
Availability measured from the office with `scripts/probe.sh` (one request every 0.5–1 s).

| # | Test (ticket) | How | Started | Recovered | **RTO** | Failed requests | Data | Manual steps |
|---|---|---|---|---|---|---|---|---|
| 1 | Scale out 2→4 and in 4→2 (#657668) | `kubectl scale`, both tiers | 11:29:05 | 4/4 ready 11:29:13 | scale-out **8 s** | 0 | — | the scale command only |
| 2 | Pod kill, backend (#657661) | delete 1 of 2 pods during load | 12:11:17.657 | 12:11:24.873 | **7.216 s** | not isolated in the probe | 7/30 201, 23/30 409 in the load batch | none |
| 3 | Pod kill, frontend (#657661) | delete 1 of 2 pods | 12:12:03.641 | 12:12:05.104 | **1.463 s** | not isolated in the probe | — | none |
| 4 | MySQL restart (#658171) | delete `opsflow-mysql-0` | 12:15:15 | backend ready 12:15:35 | **20 s** | 6 (2×503, 4×000) | row counts identical; backend restarts 0 | none; backend restarts 0 |
| 5 | Instance reboot (#658172) | `aws ec2 reboot-instances` | Not provided | Not provided | **Not provided** | Not provided | Not provided | none |
| 6 | Timed rebuild (#658173) | Terraform + runbook §9 + restore | Not provided | Not provided | **Not provided** | outage | restored from S3 | runbook §9 (followed by a non-author) |
| 7 | Bad release + rollback (#658154) | v1.0.2 → v1.0.1 by pipeline | Not provided | Not provided | rollback **Not provided** | Not provided | — | Abort + Build Now + approve |

| Measure | Value |
|---|---|
| RTO pod failure | backend **7.216 s**; frontend **1.463 s** |
| RTO database failure | **20 s** |
| RTO instance reboot | Not provided |
| **RTO total loss of PROD (rebuild + restore)** | **Not provided** |
| **RPO** | worst case **15 min** (backup schedule); rebuild measurement not provided |
| Scaling resource use | node CPU 6% / memory 2070 Mi at 2 replicas → CPU 5% / memory 2155 Mi at 4 |

Evidence: Redmine #657668, #657661, #658171, #658172, #658173, #658154.
