# Day 5 release, rollback and resilience record

Team Antares (T02) · 27 November 2026 · Sujoy Sadhu

## Rolling release v1.0.1 (#657666)

Tag `v1.0.1` points to `81f30bb8c2e4b122c8e33ec0014375831c9ad0fb` (PR #39). Backend and frontend use readiness-gated rolling updates with `maxUnavailable: 0` and `maxSurge: 1`.

The workstation probe requested `/api/version` with a configured 0.5 s sleep between requests from 11:33:26 to 11:45:34 Dhaka time. **541 succeeded and zero failed**. The last observed v1.0.0 response was 11:42:25.014 and the first v1.0.1 response was 11:42:26.362.

Evidence: `d5-02.1-release-probe.txt`, `d5-02.1-release-pods.txt`. Jenkins run number and approval timestamp require the Jenkins console.

## Bad release and rollback (#658154)

PR #40 set the backend database port to 3307 for the controlled test. Tag `v1.0.2` points to `d2cf6895f2bcb66975638549aa2763a2ecde6b3c`. The new backend process reported v1.0.2 at 06:52:54.644 UTC and logged a database timeout at 06:52:59.653 UTC. Kubernetes recorded readiness failures and the existing v1.0.1 replicas remained available. The rollback used the earlier v1.0.1 release. PR #41 reverted the deliberate change on main.

| Probe window (Dhaka) | Successful | Failed | v1.0.2 responses |
|---|---:|---:|---:|
| 12:19:49–13:24:37 | 2547 | 4 | 0 |
| Follow-up through 13:27:17 | 114 | 0 | 0 |

All four failures were recorded as HTTP code 000. The probe and pod logs alone do not establish their cause or the exact approval, first operator detection, rollback start and verification times. Calculate those durations from the matching Jenkins runs before reporting them.

Evidence: `d5-02.3-rollback-probe.txt`, `d5-02.3-rollback-pods.txt`, `d5-02.3-detect.txt`.

## Timed PROD rebuild (#658173)

All rebuild times below are UTC. T0 and T1 were logged in Dhaka time and converted using UTC+6.

| Milestone | UTC | Evidence |
|---|---|---|
| Pre-rebuild backup uploaded | 08:27:31 | `opsflow-20261127T082724Z.sql.gz` in the PROD backup bucket |
| T0 Terraform apply started | 08:39:36 | Rebuild timing log |
| T1 Terraform finished | 08:40:41 | 1 added, 3 changed, 1 destroyed |
| T2 bootstrap first observed complete | 08:46:10 | Rechecked at 08:47:28 |
| Admin bootstrap observed complete | 08:49:32 | Bootstrap log. Jenkins credential update time was not recorded |
| T4 app verified with seed data | 09:01:15 | Rebuild timing log |
| Restore job | 09:16:20–09:16:26 | S3 download and import completed |
| T5 restored data verified | 09:22:12 | SQL and API verified both marker orders |

**Observed rebuild RTO: 42 min 36 sec.** The 6 sec restore is one step within that total. The first restore attempt used the wrong object key and failed at download. The retry used the exact uploaded key and restored 12 products, 21 orders, 24 order items and 21 order events.

**Measured RPO: unverified.** Both marker orders were present after restore. DR-5 schedules backups every 15 minutes, which is the recovery-point target if backups complete successfully on schedule. The last upload was 12 min 5 sec before T0. That gap does not measure actual data loss.

Runbook §9 was exercised. Operator interventions included refreshing the SSH host keys and Jenkins credential for the rebuilt cluster and correcting the restore filename. The existing VPC `vpc-0a46152eeb09ad589` (`10.12.0.0/16`), subnet CIDR `10.12.1.0/24` and EIP `23.20.55.236` were retained. Both CloudWatch alarms referenced replacement instance `i-0f3af24ff64f48060` and reported OK. The ingress snapshot listed ports 22, 30080, 30091 and 30092 from the office /32. The saved workstation checks reported 6443 and 3306 unreachable. Prometheus target status requires separate monitoring evidence.

Evidence: `d5-04.4-backup-before.txt`, `d5-04.4-rebuild-plan.txt`, `d5-04.4-rebuild-apply.txt`, `d5-04.4-rebuild-times.txt`, `d5-04.4-bootstrap.txt`, `d5-04.4-restore.txt`, `d5-04.4-after-checks.txt`, `d5-04.4-marker-orders.txt`.

## Instance reboot (#658172)

| Item | Result |
|---|---|
| AWS reboot requested and accepted | 09:41:57 UTC, instance `i-0f3af24ff64f48060` |
| First failed readiness probe | 09:41:59.930 UTC |
| Last failed readiness probe | 09:42:51.639 UTC |
| First HTTP 200 after failures | 09:42:55.915 UTC |
| Observed recovery time | **58.915 sec (about 59 sec)** from request to first HTTP 200 |
| Probe totals | 206 successful, 13 failed |
| Post-reboot check | At 09:44:22 UTC the node was Ready and both backend pods, both frontend pods and MySQL were Running and Ready |

The test required no manual workload restart or redeploy. The probe originally logged in Dhaka time. The table converts its timestamps to UTC.

Evidence: `d5-04.3-reboot.txt`, `d5-04.3-reboot-probe.txt`.
