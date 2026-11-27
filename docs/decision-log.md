# Decision log — Team Antares (T02)

Every significant choice has a short decision record (context, options, decision, consequences, own evidence) — Handbook 3.7.

| DR | Decision | Status | Date | Record | Evidence |
|---|---|---|---|---|---|
| DR-1 | K3s (same version) in DEV and PROD; NodePort 30080 entry point | Final | 25 Nov | [dr-1-kubernetes-distribution.md](dr-1-kubernetes-distribution.md) | idle/load measurements, reboot test |
| DR-2 | Commit-SHA tags + deploy by digest; Trivy gate = fixable CRITICAL | Accepted | 25 Nov | [dr-2-image-versioning-trivy-gate.md](dr-2-image-versioning-trivy-gate.md) | Trivy reports, digest checks |
| DR-3 | Jenkins → PROD over an SSH tunnel with a forward-only user; namespace-scoped deployer | Accepted | 26 Nov | [dr-3-prod-access.md](dr-3-prod-access.md) | tunnel proof, 6443 closed, release runs |
| DR-4 | Separate monitoring VM; PROD scraped via NodePorts from the office /32 | Accepted | 26 Nov | [dr-4-monitoring-connectivity.md](dr-4-monitoring-connectivity.md) | targets UP, dashboard, alert test |
| DR-5 | mysqldump CronJob every 15 min to S3 with the instance role | Accepted | 27 Nov | [dr-5-backup.md](dr-5-backup.md) | backups in S3, restore verified, rebuild |

Other recorded decisions: assumptions and deviations in [assumptions-log.md](assumptions-log.md) (A-01…A-29, DEV-01);
release and rollback procedure in [runbook.md](runbook.md); vulnerability decisions in [trivy-triage.md](trivy-triage.md).
