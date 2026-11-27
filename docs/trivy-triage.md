# Trivy triage table — Team Antares (T02)

Every HIGH or CRITICAL finding that Trivy reports for `opsflow-antares-backend` or `opsflow-antares-frontend` gets a decision here (DR-2).
A CVE may be added to `.trivyignore` **only** if it has a row here with status `Accepted`, a reason, an owner and a review date.

- **Gate (DR-2):** the pipeline fails on any CRITICAL with a fix available. HIGH and unfixed CRITICAL are reported, not blocking.
- **Source:** Jenkins job `opsflow` → branch `main` → build artifacts `reports/trivy-<repo>-<commit>.txt`.
- **Review:** daily until the freeze (Fri 27 Nov), and whenever a base image changes.

## v1 — 25 Nov 2026

Trivy 0.76.2, vulnerability DB of 25 Nov 2026, run in the DEV VM before the first full pipeline run (raw JSON reports kept in the team's evidence folder, not in Git).

### Before (images `…:1735250`, built from the Day 2 Dockerfiles)

| Summary | Backend (`node:24-alpine`, Alpine 3.24.4) | Frontend (`nginx-unprivileged:1.27-alpine`, Alpine 3.21.3 — **end of life**) |
|---|---|---|
| CRITICAL — distinct CVEs (findings; all fixable) | 0 | **2 (3 findings)** |
| HIGH — distinct CVEs (findings; all fixable) | 6 (6) | 50 (65) |
| DR-2 gate | pass | **FAIL** — the pipeline would stop at Scan |

Second attempt, frontend on `nginx-unprivileged:1.30-alpine3.24` (current stable, published 19 Oct 2026): still **5 fixable CRITICAL** (nginx 1.30.6 → 1.30.7, brotli-libs 1.2.0 → 1.2.1) and 13 fixable HIGH CVEs (15 findings) → gate **FAIL**. The base image was older than the Alpine security fixes.

### Findings and decisions

| CVE | Image | Package (installed → fixed) | Severity | Fix available | Decision | Reason / action | Owner | Review by |
|---|---|---|---|---|---|---|---|---|
| CVE-2026-111497 | frontend | brotli-libs 1.1.0-r2 → 1.1.1-r0 | CRITICAL | yes | **Fixed now** | `apk upgrade` in the runtime stage | Sujoy | 26 Nov |
| CVE-2026-31789 | frontend | libcrypto3, libssl3 3.3.3-r0 → 3.3.7-r0 | CRITICAL | yes | **Fixed now** | Base moved off end-of-life Alpine 3.21 to Alpine 3.24 | Sujoy | 26 Nov |
| CVE-2026-113425, -121810, -123007, -123633 | frontend (1.30 base) | nginx 1.30.6-r1 → 1.30.7-r0 | CRITICAL | yes | **Fixed now** | Base moved to nginx mainline `1.31-alpine3.24`, which contains the fixes | Sujoy | 26 Nov |
| 50 HIGH CVEs (65 findings: openssl, curl, libexpat, libpng, libxml2, libxslt, musl, pcre2, zlib, nghttp2, c-ares, tiff) | frontend | Alpine 3.21 packages | HIGH | yes | **Fixed now** | Same base-image change + `apk upgrade` | Sujoy | 26 Nov |
| CVE-2026-102276, CVE-2026-102278 | backend | brace-expansion 5.0.9 (inside npm) | HIGH | yes | **Fixed now** | Only in npm's bundled libraries; the runtime never runs npm → npm/npx/yarn removed from the runtime image | Sujoy | 26 Nov |
| CVE-2026-109383, -109869, -19534, -87018 | backend | undici 6.28.0 (inside npm) | HIGH | yes | **Fixed now** | Same: npm removed from the runtime image | Sujoy | 26 Nov |

### After (Dockerfile changes, test images built 25 Nov 2026)

| Summary | Backend | Frontend (`nginx-unprivileged:1.31-alpine3.24` + `apk upgrade`) |
|---|---|---|
| CRITICAL | 0 | 0 |
| HIGH | 0 | 0 |
| DR-2 gate | **pass** | **pass** |
| Runs as | uid 1000 (`node`) | uid 101 (`nginx`) |
| Image size | 270 MB (was 262 MB) | 112 MB (was 74 MB) |
| Functional check | `scripts/verify-env.sh` on DEV: all checks passed | `scripts/verify-env.sh` on DEV: all checks passed |

Trade-off recorded: `apk upgrade` adds a layer (larger images) and makes the OS packages depend on the build date. This is acceptable because each image is **built once** and then promoted by digest (DR-2); the exact packages are fixed in the pushed image.

`.trivyignore` stays **empty**: no accepted exceptions in v1.

**Decision values:** `Fix now` (change in this sprint), `Fix in base image` (wait for the upstream image), `Accepted` (listed in `.trivyignore`, with justification), `Not applicable` (code path not used — explain).

## Change history

| Date | Change | By |
|---|---|---|
| 25 Nov 2026 | v1: first scan; frontend base image and backend runtime hardened; gate passes for both images | Sujoy |
| 27 Nov 2026 | Day 5 review pending. Capture the main commit and both Trivy artifacts, record HIGH and CRITICAL totals, confirm gate status, and document any triage decisions. | Sujoy |
