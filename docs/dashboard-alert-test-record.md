# Dashboard and alert test record — Day 5 (Fri 27 Nov 2026)

Team Antares (T02). Platform: monitoring VM on Fahim's workstation (DR-4). Times Dhaka (UTC+6) unless noted UTC.

## 1. Dashboard (D5-01.1, #657653)
| Item | Value |
|---|---|
| Name | **Nexora OpsFlow — Team Antares** (uid `opsflow-team-antares`), provisioned from `monitoring/grafana/provisioning/dashboards/` |
| Data | Real data only: blackbox probe, backend `/metrics` (one pod sampled, ClientIP affinity), `kube-state-metrics`, and `node-exporter` (added via PR #47); labels `team=antares`, `env=dev\|prod` |
| Panels (17) | Availability (now / over time), scrape targets up, OpsFlowDown state, health-check response time, API requests/s, 5xx/s, p95 latency, ready replicas, container restarts, orders/hour, backend memory & CPU, plus Node CPU %, Node RAM %, Node RAM bytes, Node Disk `/` — each DEV vs PROD |
| Screenshots | `d5-01-dashboard.png` (normal, 09:43:51), `Screenshot 2026-11-27 115902.png` (alert firing, 11:59:02), `Screenshot 2026-11-27 194851.png` (node-exporter DEV panels), `Screenshot 2026-11-27 213151.png` (DEV + PROD UP, 4 targets each) |

## 2. Alert (D5-01.2, #657654)
| Item | Value |
|---|---|
| Rule | `OpsFlowDown`: `probe_success{job="opsflow-availability"} == 0` for `1m`, severity `critical` (`monitoring/alerts.yml`); plus `AvailabilityProbeMissing` (`up == 0` for `2m`, severity `warning`) |
| Probe | Blackbox `http_2xx` every 15 s: PROD `http://23.20.55.236:30080/health/ready` (full stack), DEV `http://192.168.150.231:30091/health/ready` (backend + DB) |
| Notification path | Prometheus → Alertmanager (`http://192.168.56.60:9093`), shown in Grafana, plus Gmail SMTP (`smtp.gmail.com:587`, PR #49) sending `[FIRING]` and `[RESOLVED]` emails (`send_resolved: true`) |
| CloudWatch alarm notifications | SNS topic `nexora-antares-alerts` → e-mail on `ALARM` and `OK` (`terraform/cloudwatch.tf`) |

## 3. Alert test (D5-01.3, #658153)
Controlled outage on PROD (`opsflow-frontend` scaled `2 → 0 → 2`). `d5-01-alert-actions.txt` timestamps are UTC and converted below to Dhaka time (UTC+6).

| Moment | Time (Dhaka, UTC+6) | Evidence |
|---|---|---|
| Outage started (`opsflow-frontend` → 0 replicas) | `11:54:02` (`05:54:02 UTC`) | `.evidence/d5-01-alert-actions.txt` |
| First failed probe / Alert pending (`activeAt`) | `11:54:22` (`05:54:22.327 UTC`) | `.evidence/d5-01-alert-watch.txt` |
| **Alert firing** (`Alertmanager startsAt`) | **`11:55:22`** (`05:55:22.327 UTC`) | `.evidence/d5-01-alert-watch.txt`, `prometheus alert.png`, `alertmanager.png`, `Screenshot 2026-11-27 115902.png` |
| Recovery started (`opsflow-frontend` → 2 replicas) | `12:03:08` (`06:03:08 UTC`; ready `12:03:14`) | `.evidence/d5-01-alert-actions.txt` |
| **Alert resolved** | **`12:03:24`** | `.evidence/d5-01-alert-watch.txt` (`CHANGE` line), `Screenshot 2026-11-27 120406.png` |
| Time to alert / time to resolve | **80 s** (1m 20s) / **16 s** (10 s after rollout ready) | Calculated from `d5-01-alert-actions.txt` and `d5-01-alert-watch.txt` |

## 3b. CloudWatch alarm e-mail test
| Moment | Time |
|---|---|
| `cpu-high` set to ALARM by hand (Sujoy: `"D5 notification test (manual, Sujoy)"`) | `11:18:47` (`05:18:47 UTC`) |
| `"ALARM: nexora-antares-prod-cpu-high"` e-mail received | `11:18` (`05:18:47 UTC`, `Screenshot 2026-11-27 213216.png`) |
| Alarm back to OK (CloudWatch re-evaluated the real CPU) | `11:19:56` (`05:19:56 UTC`) |
| `"OK: nexora-antares-prod-cpu-high"` e-mail received | `11:19` (`05:19:56 UTC`, `Screenshot 2026-11-27 213710.png`) |

Evidence: `Screenshot 2026-11-27 213216.png` (`ALARM`) and `Screenshot 2026-11-27 213710.png` (`OK`) from AWS Notifications SNS e-mail.

## 4. Real incidents seen by the alert
| Event | Fired | Resolved | Notes |
|---|---|---|---|
| MySQL restart test (Moshrekul, 12:15:15–12:15:35) | Did not fire (outage 20 s < 1 min `for` window) | — | Confirmed from `docs/resilience-test-results.md` #4 |
