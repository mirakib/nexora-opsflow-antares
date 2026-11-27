# OpsFlow v1.0 — Assumptions Log

| | |
|---|---|
| **Project** | OpsFlow v1.0 — Release Engineering & Cloud Delivery (client: Nexora Distribution Ltd.) |
| **Team** | Antares (T02): Moshrekul Islam (lead), Sujoy Sadhu, Fahim Ahmed |
| **Location** | `docs/assumptions-log.md` |
| **Status** | Living document. Updated whenever an open point is found or an assumption changes |
| **Last updated** | Thu 26 Nov 2026 (Day 4) |
| **Related** | DR-1 to DR-4, `docs/runbook.md`, `docs/release-v1.0.0.md`, `docs/cost-record.md`, `docs/trivy-triage.md` |

## 1. Purpose

The Project Handbook and the AWS Usage Guidelines do not answer every question, and the Engineering Lead does not
answer questions during the engagement. Where something is unclear, missing or conflicting, the team decides and
records the decision here (Handbook 2.2, 6.2 D1-02).

This log holds **team interpretations and deviations**, not changes to the handbook. Larger design decisions have
their own decision record (DR-n); this log links to them.

## 2. How to read and maintain this log

| Column | Meaning |
|---|---|
| **ID** | `A-nn` for an assumption, `DEV-nn` for a known deviation from a rule. IDs are never reused |
| **Day** | Day it was recorded: D1 Mon 23 Nov, D2 Tue 24 Nov, D3 Wed 25 Nov, D4 Thu 26 Nov |
| **Area** | Part of the project it affects |
| **Open point** | What the handbook or repository leaves unclear, or what conflicts |
| **Assumption / decision** | What the team chose to do |
| **Rationale / source** | Why this choice is reasonable, with the rule or document it is based on |
| **Impact if wrong** | What breaks or must change if the assumption turns out to be false |
| **Owner** | Person responsible for the entry |
| **Status** | See below |
| **Evidence** | Ticket, PR, decision record or evidence file |

| Status | Meaning |
|---|---|
| `Open` | Recorded, not yet confirmed; work continues on this basis |
| `Accepted` | Agreed by the team and in use |
| `Validated` | Confirmed by a test, a measurement or a review |
| `Revised` | Replaced by a newer entry (the new ID is named) |
| `Closed` | No longer relevant, or the deviation is fixed |

**Rules:** one row per open point; describe it neutrally; never present a guess as a fact; when an assumption
changes, set the old row to `Revised` and add a new row instead of deleting history.

## 3. Baseline: constraints stated by the handbook

These are given conditions, not team assumptions. They are listed so every entry below can be checked against them.

| # | Constraint (Handbook 1.8) |
|---|---|
| C-1 | Five delivery days; release freeze Friday 27 Nov 2026 |
| C-2 | AWS budget $10 per team; no free tier or credits assumed |
| C-3 | Single-node Kubernetes per environment; Amazon EKS out of scope |
| C-4 | No managed databases, NAT gateways or load balancers |
| C-5 | High availability is designed and costed, not built |
| C-6 | OpsFlow application code is not modified |
| C-7 | Database and cluster administration ports are never public |
| C-8 | Only synthetic sample data; internet access available for packages and base images |

## 4. Assumptions register

### Day 1 — Mon 23 Nov 2026 (understand the engagement, plan, DR-1)

| ID | Area | Open point | Assumption / decision | Rationale / source | Impact if wrong | Owner | Status | Evidence |
|---|---|---|---|---|---|---|---|---|
| A-01 | Kubernetes | Handbook allows K3s, Kind or Minikube; no preference given | **K3s**, same version (v1.37.2+k3s1) in DEV and PROD | Smallest footprint, runs as a systemd service (survives reboot), built-in `local-path` storage, one install command for both environments | Different distribution would change provisioning, storage and the PROD bootstrap | Team | Validated | DR-1; reboot test 25 Nov |
| A-02 | Workflow | Handbook requires PRs and reviews but not the exact rules | GitHub Flow, branch `feature/RM-<id>-<desc>`, commit messages `refs #<id>`, 1 approval, no squash, no force-push | Traceability from commit to Redmine ticket (Handbook 4.4) | Unlinked work cannot be reviewed | Moshrekul | Accepted | `docs/repository_rules_standards.md` |
| A-03 | Workflow | Commit `88c6372` (rules + this log) went directly to `main` | Accepted once; every later change goes through a PR | It was made before the PR rule was in place | None now; recorded for transparency | Moshrekul | Closed | Git history |
| A-04 | Backend tests | The run instructions do not say which Node version or where to run the tests | `npm ci && npm test` in a throw-away `node:24-alpine` container with the source mounted read-only; the same in the pipeline Test stage | Same Node version as the runtime image; no Node needed on the workstation | Tests could pass locally and fail in CI | Team | Validated | Jenkins Test stage |
| A-05 | Data | Only synthetic data allowed (C-8) | Only the seed data shipped in `database/`; no real customer data in any environment | Handbook 1.8 | — | Team | Accepted | `database/` |

### Day 2 — Tue 24 Nov 2026 (DEV environment, containers, Jenkins)

| ID | Area | Open point | Assumption / decision | Rationale / source | Impact if wrong | Owner | Status | Evidence |
|---|---|---|---|---|---|---|---|---|
| A-06 | Build | `backend/` and `frontend/` had no `package-lock.json`, so `npm ci` cannot run and builds are not reproducible | Lock files generated once with `npm install` (Node 24) and committed | A lock file is a build file, not application code, so C-6 is respected | Without it, every build may resolve different dependency versions | Team | Accepted | D2 PR (lock files) |
| A-07 | DEV VM | `provision.sh` did not install Docker, but builds and Jenkins need it | Docker installed by `vagrant/provision.sh`, idempotently | `vagrant destroy && vagrant up` must rebuild DEV with no manual steps (Handbook 3.2) | A hand-installed Docker would be lost on rebuild | Team | Validated | `vagrant/provision.sh` |
| A-08 | DEV VM | Diagram v1 showed DEV at 192.168.56.10; the Vagrantfile uses 192.168.56.50 | **192.168.56.50** everywhere; diagram corrected | The running system is the reference (Handbook 4.6) | Reviewers would see a diagram that does not match | Team | Closed | `docs/architecture-v1.png` |
| A-09 | Entry point | Handbook does not say how OpsFlow is exposed | Only the frontend is exposed, as **NodePort 30080**; backend and MySQL are ClusterIP; nginx proxies `/api/` and `/health/`; `/metrics` returns 404 at the entry point | Plain Kubernetes, no Ingress controller; fixed URL for tests and monitoring; MySQL never leaves the cluster (C-7) | Security group, diagram and smoke tests would change | Team | Validated | DR-1 "Entry point" |
| A-10 | DEV K3s | DEV install differs from DR-1: version not pinned, Traefik enabled, kubeconfig mode 644 | Accepted for DEV only: installed version is the same, Traefik serves nothing, 644 lets the `vagrant` user run `kubectl`; Jenkins uses its own copy (mode 600) | DEV-only convenience; PROD follows DR-1 exactly | A rebuild could install a newer K3s than PROD | Team | Open | RM-656445 |
| A-11 | Secrets | Handbook forbids secrets in Git but gives no method | DB passwords are generated **inside the cluster** by `scripts/create-dev-secrets.sh` (Secrets `opsflow-db-app`, `opsflow-mysql-root`); never in Git or images | Handbook 4.3, 5.2 | A leaked secret is a security incident | Team | Accepted | `scripts/create-dev-secrets.sh` |
| A-12 | Probes | Handbook asks for probes but not their design | Backend readiness checks the database; liveness does not | No traffic while the DB is down, and no restart loop: proven when MySQL came up later with 0 backend restarts | Backend would restart in a loop during DB outages | Team | Validated | D2-03.3 logs |
| A-13 | DEV rebuild | After a VM rebuild, images and workloads were not restored by provisioning alone | The pipeline's **Deploy DEV** stage restores OpsFlow after a rebuild (push to `main` or Build Now) | Keeps provisioning simple; the pipeline is the single way to deploy | DEV would stay empty after a rebuild | Team | Validated | Jenkinsfile, D3-02 |

### Day 3 — Wed 25 Nov 2026 (pipeline, Terraform, PROD infrastructure)

| ID | Area | Open point | Assumption / decision | Rationale / source | Impact if wrong | Owner | Status | Evidence |
|---|---|---|---|---|---|---|---|---|
| A-14 | Network access | Guidelines require an "approved source" for PROD access | Approved source = office public IP **119.148.18.62/32** (`checkip.amazonaws.com` from the office, 25 Nov); never `0.0.0.0/0` | Guidelines 3.4; Terraform rejects `0.0.0.0/0` | If the IP changes, SSH, Jenkins and Prometheus lose PROD → update `approved_cidrs` and re-apply | Sujoy | Validated | `terraform/security.tf` |
| A-15 | Network | The VPC CIDR is not the team range in the guidelines | See **DEV-01** (section 5) | — | — | Sujoy | Revised → DEV-01 | #657789 |
| A-16 | Terraform state | Guidelines allow local or remote state | Local state on Sujoy's workstation; only Sujoy applies; backed up privately; never committed | Simplest within the timebox (Guidelines 6.1) | Only one person can apply; state lost if the laptop fails | Sujoy | Revised → A-29 | Day 3 work log |
| A-17 | CI identity | Jenkins runs outside AWS (in the DEV VM) and cannot use an instance role | IAM user `nexora-antares-ci` with the academy permissions boundary, allowed only to push/pull the two ECR repositories; its key is stored only in Jenkins credentials | Guidelines 2.3, 5.1, 5.3; Handbook 5.2 | Jenkins could not push images | Sujoy | Accepted | `terraform/iam.tf` |
| A-18 | Images | Handbook requires traceable images, not a tag scheme | Tag = 7-character commit SHA, OCI revision label, deploy **by digest**; ECR tags mutable | Appendix A; digests make a re-pushed tag harmless | Pods could run a different build than tested | Sujoy | Validated | DR-2 |
| A-19 | Security gate | The team sets the Trivy severity gate | Fail on CRITICAL with a fix; report HIGH and CRITICAL; exceptions only via `.trivyignore` + triage row | Blocks actionable risks without a permanently red pipeline | Unfixed CRITICALs pass → daily triage review | Sujoy | Accepted | DR-2, `docs/trivy-triage.md` |
| A-20 | Sizing / cost | Instance size not given; Billing data lags up to 24 h | One **t3.medium**, 30 GB gp3 encrypted, standard CPU credits; spend estimated from hourly prices until Billing shows the Team tag | Fits K3s + OpsFlow + MySQL; ≈ $1.20/day, within C-2 | Over budget or out of memory | Sujoy | Validated | `docs/cost-record.md`, DR-1 §5 |

### Day 4 — Thu 26 Nov 2026 (PROD release, monitoring)

| ID | Area | Open point | Assumption / decision | Rationale / source | Impact if wrong | Owner | Status | Evidence |
|---|---|---|---|---|---|---|---|---|
| A-21 | PROD storage | Handbook asks for "MySQL with EBS-backed storage" | K3s `local-path` PVC (2 Gi) on the instance's **encrypted gp3 EBS root volume**; one volume, delete-on-termination; off-instance backup in DR-5 | Meets the requirement without a second volume (cost) | Data lost if the instance is replaced → DR-5 backups | Moshrekul | Accepted | `k8s/prod/20-mysql.yaml` |
| A-22 | PROD access | How Jenkins reaches PROD is the team's decision | **SSH tunnel** to 127.0.0.1:6443 as `jenkins-tunnel` (no shell, forward to 6443 only); ServiceAccount `jenkins-deployer` limited to `opsflow-prod`, no Secrets; port 6443 stays closed | C-7; least privilege at SSH and Kubernetes level | API exposed or Jenkins over-privileged | Sujoy | Validated | DR-3, `.evidence/d4-dr3-tunnel-proof.txt` |
| A-23 | Engineer access | Guidelines forbid shared keys | Every engineer has their own SSH key in `extra_admin_public_keys`; PROD was replaced once (`-replace`) because `user_data` is ignored after creation | Guidelines 2.2 | Shared key → no accountability | Sujoy | Validated | PR #23 |
| A-24 | Release | Handbook requires promotion of the tested image with approval | Release = Git tag `v1.0.x` on a commit already green on `main` → manual approval → ECR retag (no rebuild, digest checked) → deploy → verify | Handbook 3.4; DR-2 "built once" | PROD could run an untested build | Sujoy | Validated | `docs/release-v1.0.0.md` |
| A-25 | PROD image pull | DEV uses an `ecr-pull` Secret; PROD's ServiceAccount cannot manage Secrets | PROD pulls via the kubelet **ECR credential provider** and the instance role; no `ecr-pull` Secret on PROD | No credentials stored in the cluster | Image pulls fail after token expiry | Moshrekul | Validated | `k8s/prod/`, DR-1 |
| A-26 | Monitoring | Where monitoring runs and how it reaches PROD | Separate monitoring VM on Fahim's workstation; PROD NodePorts 30091/30092 allowed only from the office /32 | Handbook 3.5, 9.2; Guidelines 8.2 (pull only) | Monitoring breaks outside the office (by design) | Fahim | Validated | DR-4 |
| A-27 | Monitoring | Jenkins has no cluster-wide rights on PROD | kube-state-metrics on PROD is applied once by an engineer, by hand, as documented in the runbook | Keeps the Jenkins Role namespace-only (DR-3) | A PROD rebuild needs this manual step | Fahim | Accepted | DR-4, `docs/runbook.md` |
| A-28 | Release fixes | Two release attempts failed (Promote, Deploy PROD) | Each fix merged through a PR, `main` built green on DEV, then the tag moved to the new commit | Every release promotes exactly what DEV verified | A tag could point at an untested commit | Sujoy | Validated | `docs/release-v1.0.0.md` |
| A-29 | Terraform state | Review AP #657788: state must not live on one workstation | State in S3 bucket `nexora-antares-tfstate-a0cd33` (versioned, encrypted, public access blocked), key `prod/terraform.tfstate`, S3 native locking; replaces A-16 | AWS Usage Guidelines naming table; state contains the CI secret | — | Sujoy | Validated | #657788, `terraform/backend.tf` |

## 5. Known deviations from rules

### DEV-01 — VPC CIDR is 10.12.0.0/16 instead of the Antares range 10.62.0.0/16

| | |
|---|---|
| **Recorded** | Day 3 (as an assumption), reclassified as a deviation Day 4 after Review #657787 |
| **Rule** | AWS Usage Guidelines 3.3: team T02 Antares uses **10.62.0.0/16** |
| **Actual** | `vpc_cidr = 10.12.0.0/16`, `public_subnet_cidr = 10.12.1.0/24` (PROD VPC `nexora-antares-prod-vpc`) |
| **Cause** | The value was taken from the team's AWS access email. The team assumed the issued value overrode the guidelines table and did not check the two against each other |
| **Impact now** | Functionally none: the VPC is isolated, has no peering or VPN, and nothing routes between team VPCs. Risk: overlap with another team's range if VPCs are ever connected, and non-compliance with 3.3 |
| **Ticket** | AP #657789 (Review #657787) |
| **Owner** | Sujoy (Terraform, apply); Fahim (this record) |
| **Status** | **Open**: fix planned |

**Why it is not changed in place:** a new VPC CIDR forces Terraform to **replace** the VPC, subnet, route table,
security group and the PROD instance (a new server; MySQL data on its root volume is lost). The Elastic IP is kept and
re-attached, so the URL 23.20.55.236 does not change.

**Plan to fix:**

| Step | Action | Who | Check |
|---|---|---|---|
| 1 | Agree a maintenance window **before the release freeze (Fri 27 Nov)**; PROD down about 30 min. Data is synthetic and re-seeded | Team | Window noted on #657789 |
| 2 | In `terraform.tfvars`: `vpc_cidr = "10.62.0.0/16"`, `public_subnet_cidr = "10.62.1.0/24"`. Update `terraform.tfvars.example` comments in a PR | Sujoy | PR reviewed |
| 3 | `terraform plan`: expect replace of VPC, subnet, route table, association, security group, instance; EIP updated in place; nothing else destroyed | Sujoy | Plan saved in `.evidence/` |
| 4 | `terraform apply`; wait for user data (K3s, ECR credential provider, `jenkins-tunnel`, keys) | Sujoy | Node `Ready` |
| 5 | Re-run the PROD bootstrap from the runbook: namespace, RBAC, Secrets, kube-state-metrics; update Jenkins `prod-kubeconfig` (new token) and the PROD host key | Sujoy, Moshrekul | Runbook checklist |
| 6 | Re-deploy `v1.0.0` (Build Now on the tag → approve) | Sujoy | `VERIFY PASSED: opsflow-prod`, same digests as DEV |
| 7 | Re-check: 6443 closed, DR-3 tunnel proof, Prometheus PROD targets UP | Sujoy, Fahim | Evidence files |
| 8 | Set DEV-01 to `Closed` with the evidence links | Fahim | This log |

**If the window is not possible before the freeze:** keep 10.12.0.0/16 for v1.0.0, leave DEV-01 `Open`, and do the
fix first after the freeze. The fallback is the same plan; rollback is restoring the previous tfvars values (another
replacement).

## 6. Change history

| Date | Change | By |
|---|---|---|
| Mon 23 Nov 2026 | Log created (template) | Team |
| Tue 24 Nov 2026 | Lock-file entry added | Team |
| Wed 25 Nov 2026 | Approved source, VPC CIDR, local state entries added | Sujoy |
| Thu 26 Nov 2026 | MySQL on EBS entry added | Moshrekul |
| Thu 26 Nov 2026 | Log restructured into a standard register; Day 1–4 assumptions recorded (A-01 to A-29); VPC CIDR moved to deviation DEV-01 with a fix plan (#657789); local state revised to S3 (A-29, #657788) | Fahim, Sujoy |

## 7. Sources

- OpsFlow v1.0 Project Handbook: 1.8 (constraints), 2.2 (record decisions), 3.2–3.8, 4.3–4.8, 6.2 D1-02, Appendix A.
- AWS Usage Guidelines: 2.2–2.3, 3.1–3.4, 5.1–5.3, 6.1, 7.2, 8.2, naming table.
- Team decision records DR-1 to DR-4 in `docs/`.
