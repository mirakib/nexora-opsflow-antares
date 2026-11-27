# Reflection — Fahim Ahmed

## My role and what I delivered

- Built and maintained the separate team monitoring VM (`opsflow-monitoring`, `192.168.56.60`) as code using Vagrant and Docker Compose (`monitoring/Vagrantfile`, `monitoring/provision-monitoring.sh`, `monitoring/docker-compose.yml`).
- Set up Prometheus, Blackbox Exporter, Alertmanager (with Gmail SMTP notifications for firing and resolved alerts), and the provisioned Grafana dashboard (**Nexora OpsFlow — Team Antares**) comparing DEV and PROD side by side.
- Deployed `kube-state-metrics` (`NodePort 30092`) and `node-exporter` (`NodePort 30093`) across DEV and PROD for workload health and host CPU, RAM, and disk metrics.
- Verified AWS CloudWatch EC2 metrics, backend log shipping to `/nexora/antares/backend`, `auto-recover` and `cpu-high` alarms, and SNS `ALARM`/`OK` email notifications.
- Executed the live PROD availability alert test (`OpsFlowDown` fired at `11:55:22` and resolved at `12:03:24`) and authored DR-4, Runbook v2 with `scripts/prod-bootstrap.sh`, the Production Hardening Roadmap, Architecture Diagram v2 (As-Built and Future-State HA), and `docs/dashboard-alert-test-record.md`.

## The hardest problem I faced, and how I diagnosed it

- Connecting our monitoring VM (`192.168.56.60`) on my laptop to the DEV K3s cluster (`192.168.56.50`) running in a separate host-only VM on Sujoy's laptop was the hardest networking challenge.
- I tested reachability from Windows using `Test-NetConnection` on ports `30091–30093` and coordinated Vagrant LAN port-forwarding plus Windows Firewall rules restricted to my workstation IP, with the dynamic LAN IP stored in `monitoring/.env`.
- On PROD, after the EC2 instance was rebuilt behind the same Elastic IP (`23.20.55.236`), `scp` and `ssh` failed with `Host key verification failed`; clearing the stale entry with `ssh-keygen -R 23.20.55.236`, fixing a YAML indentation issue in `monitoring/prometheus.yml.tpl`, and updating the AWS Security Group resolved it.

## A decision I would make differently, and why

- I would start `monitoring/alert-watch.ps1` before every planned PROD outage—including the timed rebuild and instance reboot—and standardize all timestamps to UTC from the start so we would not have to convert between UTC and Dhaka time afterwards.
- I would also include `node-exporter` and Alertmanager email notifications from Day 4 rather than adding them at the end of Day 5, and always run `git pull` on `main` before creating a new branch and check `git status` before committing.

## What I learned (technical and teamwork)

- This was my first time working on a collaborative project, and I learned a lot about Git workflows: how remote tracking branches work, why pulling `main` before switching branches reduces merge conflicts, linking commits with `refs #<id>`, and using non-author PR reviews with merge commits.
- I learned practical cross-VM and cloud networking: how isolated host-only networks compare with LAN port-forwarding, how Windows Firewall and AWS Security Groups (`/32` CIDR rules) protect metrics endpoints, and how Prometheus Blackbox `relabel_configs` and `ClientIP` session affinity keep probe and rate metrics accurate.
- On the teamwork side, I saw how clear hand-off messages, merge freezes, and coordinating PROD time slots keep parallel work from breaking releases.

## What I would improve next in OpsFlow

- Move Prometheus, Alertmanager, and Grafana off a local workstation VM onto a dedicated always-on monitoring host outside PROD so observability does not depend on two office laptops or DHCP LAN IPs.
- Route Alertmanager notifications to a shared team channel (Microsoft Teams or Slack) with an on-call rotation alongside email.
- Replace `ClientIP` NodePort sampling with per-pod scraping so backend metrics cover all replicas instead of a single sampled pod.
