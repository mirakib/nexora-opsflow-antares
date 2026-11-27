# DR-4 — Where the monitoring platform runs and how it reaches DEV and PROD securely

|             |                                                                           |
| ----------- | ------------------------------------------------------------------------- |
| **Status**  | **Accepted** (Thu 26 Nov 2026)                                            |
| **Team**    | Antares (T02)                                                             |
| **Redmine** | refs #657511 (story #657494)                                              |
| **Related** | `monitoring/`, `terraform/security.tf`, `vagrant/Vagrantfile`, DR-1, DR-3 |

## 1. Context

The team runs its own Prometheus and Grafana **outside PROD** (Handbook 3.5) and must see **both** environments,
labelled by team and environment (Handbook 9.2). No metrics endpoint may be public (Handbook 5.3). The
workstations are on BJIT Academy's office network with private addresses; the office reaches the internet through
one public IP, 119.148.18.62. AWS Usage Guidelines 8.2: Prometheus must **pull** from PROD; nothing in AWS can push
to the workstation. The instructor recommended a separate VM for monitoring.

## 2. Options considered

| Option                                                                                                                                        | For                                                                               | Against                                                                     |
| --------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------- | --------------------------------------------------------------------------- |
| (a) Prometheus/Grafana inside the DEV VM                                                                                                      | One machine                                                                       | Competes with Jenkins and DEV for 8 GB; DEV rebuilds would wipe monitoring  |
| **(b) Separate monitoring VM on a second workstation, scraping DEV via LAN port forward and PROD via NodePorts restricted to the office /32** | Independent of DEV and PROD; survives a PROD failure; as code (Vagrant + Compose) | Depends on the office network and two workstations being on                 |
| (c) Same as (b) but PROD over an SSH tunnel                                                                                                   | No metrics port on PROD at all                                                    | Needs SSH keys in the monitoring VM and a tunnel service; more moving parts |
| (d) Prometheus inside PROD                                                                                                                    | Simple networking                                                                 | Fails together with PROD; weak (Guidelines 8.2)                             |
| (e) Separate monitoring EC2                                                                                                                   | Always on                                                                         | Costs money; one instance per team rule                                     |

## 3. Decision

**(b).**

- **Monitoring VM** `opsflow-monitoring` (Ubuntu 22.04, 2 vCPU, 3 GB) on Fahim's workstation, built by
  `monitoring/Vagrantfile` + `provision-monitoring.sh`; Prometheus v3.16.0 and Grafana 13.3.2 by Docker Compose,
  bound to the host-only address 192.168.56.60 (not reachable from the office network).
- **Targets** (scrape every 30 s, labels `team=antares`, `env=dev|prod`):
  | Job | DEV | PROD |
  |---|---|---|
  | `opsflow-backend` (`/metrics`) | `DEV_HOST:30091` | `23.20.55.236:30091` |
  | `kube-state-metrics` | `DEV_HOST:30092` | `23.20.55.236:30092` |
- `DEV_HOST` is the office-LAN address of the DEV workstation, set in `monitoring/.env` (DHCP, so it is not fixed here).
- **DEV path:** the DEV VM is host-only on Sujoy's workstation. Vagrant forwards only 30091/30092 to the
  workstation's office-LAN address; a Windows Firewall rule allows only the monitoring workstation's IP.
- **PROD path:** NodePorts 30091/30092; the security group allows them only from 119.148.18.62/32
  (the office public IP that the monitoring VM's traffic leaves from). 6443 and 3306 stay closed.
- kube-state-metrics v2.20.0 (client-go 1.36; cluster 1.37 is within the supported skew): DEV applies it in
  `k8s/deploy-dev.sh`; PROD applies it once by an engineer (Jenkins has no cluster-wide rights on PROD, DR-3).

## 4. Consequences

- Monitoring keeps working when PROD fails; DEV and PROD are visible side by side.
- Everything is code: `vagrant destroy && vagrant up` rebuilds the monitoring VM.
  − Two workstations must be on; DHCP may change the DEV host IP → update `monitoring/.env`, `vagrant provision`.
  − Port 30091 on PROD also serves the API to the office /32 — no wider than 30080 already is.
  − The NodePort load-balances between the 2 backend replicas, so per-pod series are sampled; (c)/per-pod scraping
  is the upgrade path.
  − Working from outside the office breaks both paths (by design).

## 5. Evidence (26 Nov 2026)

- Prometheus targets page: 4 targets UP (screenshot); query `up{team="antares"}` = 4 series of value 1.
- Labels: `count by (env) (up{team="antares"})` → dev 2, prod 2.
- From a non-approved network, `http://23.20.55.236:30091/metrics` times out.
