# Repository Rules & Engineering Standards

This document defines the mandatory repository governance, branching strategy, commit conventions, and security hygiene for the **Nexora OpsFlow v1.0** release engineering project. All team members must strictly adhere to these rules throughout the engagement.

---

## 1. Repository Setup & Access Control

* **Repository Name:** `nexora-opsflow-<team>` (e.g., `nexora-opsflow-altair`)
* **Description:** `Nexora OpsFlow v1.0 – production go-live platform Team <Name>`
* **Visibility:** **Private** (Mandatory). Teams must never make their repositories public or visible to other teams.
* **Creation Method:** Import the client repository at the approved revision using GitHub's **"Import repository"** feature or a mirror push. **Do not use the Fork button** (forking a public repository creates a public fork).
* **Upstream Remote:** Add the original client repository as the `upstream` remote. **Never push** to `upstream`.
* **Collaborators:** Add all teammates and the Engineering Lead (GitHub username provided in the Team Access Sheet) as collaborators.
* **Lead Permissions:** The Engineering Lead reviews the repository but never commits. **Removing or revoking the Engineering Lead's access is a severe delivery-discipline breach.**

---

## 2. Branching Strategy (GitHub Flow)

We follow **GitHub Flow** supplemented by semantic release tags. Environment-specific branches (e.g., `dev`, `staging`, `prod`) are **strictly prohibited** to enforce the *"Build once, promote everywhere"* principle.

* **`main` Branch:**
  * Must always remain in a deployable state.
  * **No direct pushes** to `main` are allowed. All changes must arrive via reviewed Pull Requests (PRs).
  * Merging a PR into `main` automatically triggers the CI/CD pipeline to test, build, scan, and deploy to the **DEV** environment.
* **Working Branches:**
  * Must be short-lived (merged within a single delivery day).
  * **Naming Convention:** `<type>/RM-<ticket-id>-<short-description>`
    * `feature/RM-<id>-<name>` (e.g., `feature/RM-14-backend-image`)
    * `fix/RM-<id>-<name>` (e.g., `fix/RM-22-mysql-probe`)
    * `hotfix/RM-<id>-<name>` (e.g., `hotfix/RM-35-prod-rollback`)
* **Release & Freeze Tags:**
  * **Production Releases:** Tagged on `main` using semantic versioning: `v1.0.<n>` (e.g., `v1.0.0`, `v1.0.1`). Creating a release tag triggers the pipeline promotion to **PROD** (subject to manual approval).
  * **Release Freeze Tag:** At **16:30 on Friday, 27 November**, the final commit on `main` must be tagged as `v1.0-prr`.

---

## 3. Commits & Pull Request (PR) Workflow

Because private repositories on personal GitHub accounts lack automated branch protection enforcement, **the team enforces these rules manually**. Violations are audited directly from the Git history.

* **Commit Messages:**
  * Every commit message must start with the Redmine ticket reference: `refs #<id> <clear technical summary>` (e.g., `refs #14 Add multi-stage Dockerfile for backend`).
  * Every engineer must commit using their own Git identity.
  * When pair programming, credit your partner in the commit footer using: `Co-authored-by: Name <email@example.com>`.
* **Pull Requests:**
  * Must link to the corresponding Redmine ticket in the description.
  * Must pass all automated pipeline/CI checks before merging.
  * **Peer Review:** Must receive at least **one approval from a teammate who did not author the code**. Reviewers must understand the change before approving.
* **Merge Strategy:**
  * Use **Merge Commit** or **Rebase**.
  * **Never Squash Merge:** Individual commit history and authorship must remain fully preserved and visible.
  * **No History Rewriting:** Do not force-push (`git push --force`) or rewrite history on shared branches or `main`.

---

## 4. Directory Layout & Application Code Constraints

* **Application Code Freeze:** **Do not modify OpsFlow application source code** (frontend or backend logic). Only add infrastructure, containerisation, CI/CD, observability, and operational files.
* **Mandatory `docs/` Directory:** All project documentation and evidence records must be stored in `docs/` using clear, descriptive filenames:
  * `docs/architecture-v1.<ext>` and `docs/architecture-v2.<ext>` (source file + exported PNG/PDF)
  * `docs/wbs.md` (Work Breakdown Structure)
  * `docs/assumptions.md` (Assumptions Log)
  * `docs/dr-1-*.md` through `docs/dr-5-*.md` (Mandatory Architecture Decision Records)
  * `docs/trivy-triage.md` (Vulnerability triage table)
  * `docs/cost-record.md` (Daily AWS spend and resource tracking)
  * `docs/runbook.md` (Operations, start/stop, deployment, rollback, and restore procedures)
  * `docs/hardening-roadmap.md` (Production Hardening Roadmap with measured RTO/RPO)
  * `docs/reflection-<engineer>.md` (Individual one-page reflections)
  * `docs/RELEASE.md` (Final Release Declaration)

---

## 5. Security, Secrets & Repository Hygiene

* **Zero Secrets Policy:** **Never** commit credentials, API keys, tokens, passwords, private SSH keys (`.pem`), `kubeconfig` files, or the confidential **Team Access Sheet** to the repository.
* **`.gitignore` Maintenance:** Ensure `.gitignore` actively excludes:
  * Terraform state and variable files (`*.tfstate`, `*.tfstate.*`, `.terraform/`, `*.tfvars`)
  * Environment files (`.env`, `.env.*`)
  * Cluster configs and keys (`*kubeconfig*`, `*.pem`, `*.key`, `id_rsa*`)
  * Vagrant local state (`.vagrant/`)
* **Secret Leak Protocol:** If a secret is accidentally committed, **do not hide it**. Immediately rotate/revoke the credential, remove it from the repository, log the incident in Redmine, and notify the Engineering Lead.
* **AI-Assisted Engineering Policy:** You may use AI tools to learn, debug, or draft snippets, but you must understand and own every line committed. Never paste secrets or credentials into AI tools, and do not use autonomous agents to execute project tasks.

---

## 6. Daily Cut-Off & Release Freeze Governance

* **Daily Cut-Off (17:00 Mon–Thu | 16:30 Fri):**
  * Work sitting on unmerged feature branches at the cut-off time **does not count**.
  * All completed work must be reviewed, merged to `main`, running in its target environment, and linked to its Redmine ticket before the cut-off.
* **Release Freeze (Friday, 27 November at 16:30):**
  * Once `v1.0-prr` is tagged and `docs/RELEASE.md` is submitted, **no further commits, merges, tags, or infrastructure changes are permitted**.
  * Any repository activity after 16:30 on Friday will be visible in the Git log and will be excluded from assessment.