# Release record — OpsFlow v1.0.0

| Item | Value |
|---|---|
| Date | Thu 26 Nov 2026, <HH:MM> UTC (approval time of the successful run) |
| Git tag / commit | `v1.0.0` → `602ec74` — https://github.com/mirakib/nexora-opsflow-antares/commit/602ec74ff2d75c9d999de0bb1f3cbd7f066ce014 (merge of PR #28) |
| Backend image | `opsflow-antares-backend@sha256:68bb1f7a76f1b5d3807c086bb1d84d17a32273e92a7a6c3f20e635750c932e1d` (ECR tags `602ec74`, `v1.0.0`) |
| Frontend image | `opsflow-antares-frontend@sha256:d129de584dd0c73767876af19635a5927850703ef7d4b26fdda823992e263534` (ECR tags `602ec74`, `v1.0.0`) |
| DEV run that built, scanned and verified it | http://192.168.56.50:8080/job/opsflow/job/main/<M>/ |
| PROD promotion run | http://192.168.56.50:8080/job/opsflow/job/v1.0.0/<N>/ — approved by Sujoy Sadhu at <HH:MM> UTC |
| How it reached PROD | DR-3 SSH tunnel (`jenkins-tunnel`), ServiceAccount `jenkins-deployer`, no rebuild (ECR retag with `put-image`, digest checked) |
| PROD instance | `i-0b2fabae06e222751` (t3.medium, us-east-1a), Elastic IP 23.20.55.236 |
| PROD URL | http://23.20.55.236:30080 (office public IP /32 only) |
| PROD verification | `VERIFY PASSED: opsflow-prod` (rollout, readiness, running digest, /health/ready with database connected, frontend page, smoke test /api/products, /metrics hidden) |
| Running version | `/api/version` → `{"service":"opsflow-api","version":"1.0.0","environment":"PROD"}` |

## Same digest in DEV and PROD
| Image | DEV pods (2 each) | PROD pods (2 each) |
|---|---|---|
| backend | `sha256:68bb1f7a76f1b5d3807c086bb1d84d17a32273e92a7a6c3f20e635750c932e1d` | `sha256:68bb1f7a76f1b5d3807c086bb1d84d17a32273e92a7a6c3f20e635750c932e1d` |
| frontend | `sha256:d129de584dd0c73767876af19635a5927850703ef7d4b26fdda823992e263534` | `sha256:d129de584dd0c73767876af19635a5927850703ef7d4b26fdda823992e263534` |

Evidence: `.evidence/d4-release-digests.txt` (pod imageIDs, PROD version, ECR tags), attached to Redmine #657480.

## Release attempts (tag `v1.0.0`)
| Attempt | Commit | Result | Cause | Fix |
|---|---|---|---|---|
| 1 | `67b3d2e` | Failed at **Promote**, before any change in ECR or PROD | `/bin/sh` (dash) `echo` turned the escaped newlines in the manifest JSON into real ones; `jq` rejected it | PR #27: manifest passed through files byte-for-byte, `--image-digest` check |
| 2 | `f438306` | Failed at **Deploy PROD**; only ConfigMap `opsflow-db-init` was created in `opsflow-prod` | `k8s/prod/10–40` still used namespace `opsflow-dev`; RBAC correctly refused `jenkins-deployer` access to DEV | PR #28: PROD manifests fixed (namespace, labels, no `ecr-pull`, rolling update) |
| 3 | `602ec74` | **Success**: Resolve → Approval → Promote → Deploy PROD → Verify PROD | — | — |

Before attempts 2 and 3 the fix was merged during the merge freeze, `main` was built green (DEV deployed and verified), and the tag was moved to that commit. Every release therefore promoted exactly what DEV was running.
