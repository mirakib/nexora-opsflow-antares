# DR-2 — Image versioning and the Trivy severity gate

| | |
|---|---|
| **Status** | **Accepted** (Wed 25 Nov 2026) |
| **Team** | Antares (T02) |
| **Redmine** | refs #657071 (D3-01.3), #657073 (D3-01.4) |
| **Related** | `Jenkinsfile`, `.trivyignore`, `docs/trivy-triage.md`, DR-3 (deploy to PROD) |

## 1. Context

Every merge to `main` must produce images that are **built once**, **traceable to the commit** they came from, scanned, and then promoted unchanged from DEV to PROD (Handbook §3.4, §8.2 D3-01). The team decides the severity gate and the pipeline must enforce it exactly as written here (§8.4).

Constraints: no `:latest`; image tag rules from Handbook Appendix A (tag = short commit); ECR repositories `opsflow-antares-frontend` / `-backend`; pipeline runs in Jenkins on the DEV VM.

## 2. Image versioning

### Options considered
| Option | For | Against |
|---|---|---|
| Semantic version only (`v1.2.0`) | Readable | Needs a manual bump; two builds can share a version; not traceable to a commit |
| Build number (`build-42`) | Automatic | Meaningless outside this Jenkins; lost if Jenkins is rebuilt |
| **Short commit SHA (`e0e2af3`) + OCI revision label + deploy by digest** | Automatic, unique per commit, traceable in Git, matches Appendix A | Not human-friendly for releases (solved by a release tag on Day 4) |

### Decision
1. **Tag = 7-character commit SHA** of the commit built (`git rev-parse --short=7 HEAD`), e.g. `opsflow-antares-backend:e0e2af3`.
2. Every image also carries the label **`org.opencontainers.image.revision=<full commit SHA>`**.
3. Images are **built once**, only for `main`, in the Build stage. Later stages scan, push and deploy **that same image**; nothing is rebuilt.
4. After the push, the pipeline records each image's **sha256 digest** (`image-digests.env`, archived in Jenkins). DEV is deployed **by digest** (`…/opsflow-antares-backend@sha256:…`), and `scripts/verify-env.sh` checks that every pod runs exactly that digest.
5. ECR tags stay **mutable** (lifecycle policy needs to expire old images, and a re-run of the same commit must be able to push). Because deployments use the digest, a re-pushed tag can never change what is running.
6. **Releases (Day 4):** a Git tag `vX.Y.Z` on a commit that already passed on `main` adds the release tag to the **existing** image in ECR (retag by digest, no rebuild). PROD deploys that digest (DR-3).

## 3. Trivy severity gate

### Options considered
| Option | For | Against |
|---|---|---|
| Fail on any HIGH or CRITICAL | Strictest | Base images (Node, nginx) regularly carry HIGH findings with no fix available; the pipeline would be red most of the time and the gate would be bypassed |
| Report only, never fail | Never blocks | No gate at all — fails §8.4 |
| **Fail on CRITICAL that has a fix; report HIGH and CRITICAL** | Blocks the dangerous, actionable cases; the team can always act (upgrade) | Unfixed CRITICALs pass — they are tracked in the triage table instead |

### Decision
| Rule | Setting |
|---|---|
| Scanner | Trivy `aquasec/trivy:0.76.2` (pinned), vulnerability scanner only |
| Scope | Both images (`backend`, `frontend`), OS packages and application dependencies |
| **Gate (pipeline fails)** | Any **CRITICAL** vulnerability **with a fixed version available** (`--severity CRITICAL --ignore-unfixed --exit-code 1`) |
| Reported, not blocking | All **HIGH and CRITICAL** findings, fixed or not, in `reports/trivy-<repo>-<commit>.txt`, archived on every build |
| Accepted exceptions | Only through `.trivyignore` (one CVE per line), and **only** with a row in `docs/trivy-triage.md` giving the reason, owner and review date |
| Where | Stage **Scan**, after Build and **before** Push — an image that fails the gate never reaches ECR or DEV |
| Failure behaviour | The stage exits non-zero; Push, Deploy DEV and Verify DEV are skipped; the build is red |

## 4. Consequences

- Every image in ECR and every pod can be traced back to one commit (tag, label, digest) — Handbook §8.4 "built once and traceable".
- An unfixed CRITICAL in a base image does not block delivery, so the **triage table must be reviewed daily**, and the base image updated as soon as a fix exists.
- Scans need the Trivy vulnerability database (cached in the Docker volume `trivy-cache` on the DEV VM). The first scan of the day downloads it; the gate step reuses it with `--skip-db-update` so both steps judge the same database.
- `.trivyignore` is code: changing it needs a PR and a reviewer, like any other change.

## 5. Evidence

- Jenkins job `opsflow`, branch `main`: archived `reports/trivy-*.txt` and `image-digests.env` per build.
- First Trivy findings and decisions: `docs/trivy-triage.md` (v1, 25 Nov 2026).
- A deliberately failed run (D3-02.3) shows the pipeline stopping at the failing stage with later stages skipped.

## 6. Change history

| Date | Change | Ticket |
|---|---|---|
| 25 Nov 2026 | Accepted: commit-SHA tags + revision label + deploy by digest; gate = fixable CRITICAL | #657071 |
