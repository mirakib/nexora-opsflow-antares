# Release record — OpsFlow v1.0.0

| Item | Value |
|---|---|
| Date | Thu 26 Nov 2026, <HH:MM> UTC |
| Git tag / commit | `v1.0.0` → `<7-char>` — https://github.com/mirakib/nexora-opsflow-antares/commit/<full sha> |
| Backend image | `opsflow-antares-backend@sha256:<…>` (ECR tags `<7-char>`, `v1.0.0`) |
| Frontend image | `opsflow-antares-frontend@sha256:<…>` (ECR tags `<7-char>`, `v1.0.0`) |
| DEV run that built, scanned and verified it | http://192.168.56.50:8080/job/opsflow/job/main/<N>/ |
| PROD promotion run | http://192.168.56.50:8080/job/opsflow/job/v1.0.0/1/ — approved by Sujoy Sadhu at <HH:MM> UTC |
| How it reached PROD | DR-3 SSH tunnel, ServiceAccount jenkins-deployer, no rebuild (ECR retag) |
| PROD URL | http://23.20.55.236:30080 (office public IP only) |
| PROD verification | `VERIFY PASSED: opsflow-prod` (rollout, readiness, digest, /health/ready, smoke test, /metrics hidden) |

## Same digest in DEV and PROD
| Image | DEV pods | PROD pods |
|---|---|---|
| backend | sha256:<…> | sha256:<…> |
| frontend | sha256:<…> | sha256:<…> |
