# OpsFlow PROD release declaration

Status as of **27 November 2026**. This declaration is based on the release, rollback, resilience, backup/restore, and cost records linked below.

## Release details

| Item | Value |
|---|---|
| Current PROD release | `v1.0.1` — restored after the controlled `v1.0.2` rollback test |
| Release tag / commit | `v1.0.1` → `81f30bb8c2e4b122c8e33ec0014375831c9ad0fb` (PR #39) |
| PROD URL | [http://23.20.55.236:30080](http://23.20.55.236:30080) — restricted to the approved office IP |
| PROD instance after rebuild | `i-0f3af24ff64f48060`, `t3.medium`, `us-east-1a`; Elastic IP `23.20.55.236` |
| Backend image | `/api/version` reported `1.0.1`; deployed digest is not recorded in the available release evidence |
| Frontend image | Deployed as part of the `v1.0.1` release; image tag and digest are not recorded in the available release evidence |
| Promotion / approval evidence | Jenkins run number and approval timestamp for `v1.0.1` are not recorded; retrieve them from Jenkins before final sign-off |

The v1.0.0 image digests are recorded in [release-v1.0.0.md](release-v1.0.0.md), but they are not assumed to be the v1.0.1 digests. Confirm the deployed image IDs from the Jenkins archive or PROD pods.

## Verification and recovery

The v1.0.1 rolling-release probe recorded **541 successful requests and zero failures**. Backend and frontend Deployments use readiness-gated rolling updates with `maxUnavailable: 0`.

| Failure scenario | Observed recovery time |
|---|---:|
| Backend pod failure | 7.216 seconds |
| Frontend pod failure | 1.463 seconds |
| MySQL pod restart | 20 seconds |
| PROD instance reboot | 58.915 seconds |
| Complete PROD rebuild and restore | 42 minutes 36 seconds |
| RPO | 15-minute backup schedule is the target; measured data loss is **unverified** |

## AWS cost

The engagement budget is **$10**. The latest recorded tagged Billing amount is **$0.28 through 26 November**; the 27 November actual and cumulative total are pending Billing reconciliation. The working estimate is approximately **$0.05 per running hour** or **$0.008 per stopped hour**, plus storage, logs, backups, and requests. See [cost-record.md](cost-record.md) for the dated estimates.

## Known issues and open evidence

- **RPO is not measured.** Backups are scheduled every 15 minutes, but the rebuild test did not establish actual data loss at recovery.
- The controlled `v1.0.2` bad-release test rolled back to `v1.0.1`. Four HTTP `000` failures appeared in the broader probe window; available evidence does not establish their cause or the precise rollback duration.
- The `v1.0.1` backend/frontend digests, Jenkins build number, and approval timestamp are missing from the checked-in release evidence.
- PROD is a single EC2 instance in one Availability Zone; it does not provide instance- or AZ-level high availability.
- Day 5 Trivy review is marked pending in [trivy-triage.md](trivy-triage.md). Confirm the scan evidence for the deployed images.


## Source records

- [Release v1.0.0](release-v1.0.0.md)
- [Rollback and rebuild record](rollback-record.md)
- [Resilience test results](resilience-test-results.md)
- [Backup and restore record](backup-restore-record.md)
- [AWS cost record](cost-record.md)
- [Trivy triage](trivy-triage.md)
