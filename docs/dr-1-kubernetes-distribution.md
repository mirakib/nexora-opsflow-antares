# DR-1 — Kubernetes distribution for DEV and PROD

| | |
|---|---|
| **Status** | **Final** (Wed 25 Nov 2026) · Draft Day 1 · entry point revised and DEV measured Day 2 · PROD built and measured Day 3 |
| **Team** | Antares (T02) |
| **Redmine** | refs #656649 (Story D1-04, #656313) |
| **Related** | `docs/architecture-v1.png`, DR-3 (deploy to PROD), DR-4 (monitoring) |

---

## 1. Context

We need one single-node Kubernetes cluster in **DEV** (inside the Vagrant Ubuntu VM) and one in **PROD** (on one EC2 instance). The handbook allows **K3s, Kind or Minikube** and forbids EKS or any managed Kubernetes (§3.2, §3.3, §3.8).

The distribution must let us meet these requirements:

| # | Requirement (handbook) | Why it matters for the choice |
|---|---|---|
| R1 | Single node, small footprint. The VM is about 4 vCPU / 8 GB and also runs Jenkins and monitoring. EC2 stays within a $10 budget (§3.2, §5.5) | Less RAM for Kubernetes leaves more for the app, Jenkins and Prometheus |
| R2 | The cluster and workloads come back after a reboot with no manual steps (§3.6) | Instance-resilience test on PROD |
| R3 | MySQL uses a persistent volume. Data survives a pod restart (§3.2, §3.6) | A default StorageClass is needed |
| R4 | PROD images come only from Amazon ECR (§3.3) | The container runtime must pull from a private registry |
| R5 | Installation is automated. `vagrant destroy && vagrant up` rebuilds DEV (§3.2). Terraform + runbook rebuild PROD (§3.6) | Install must be one non-interactive command |
| R6 | OpsFlow is reachable on HTTP from the host (DEV) and from approved IPs (PROD) (§3.2, §5.3) | How easily the cluster exposes one HTTP entry point to the host |
| R7 | Same distribution in DEV and PROD | "What we test is what we run" |
| R8 | No Helm, Argo CD or service mesh (§3.8) | Must not depend on excluded tools |

## 2. Options considered

| Criterion | **K3s** | **Kind** | **Minikube** |
|---|---|---|---|
| What it is | Lightweight, certified Kubernetes. Runs as a system service directly on the host | Kubernetes nodes running as Docker containers. Built for testing Kubernetes and CI | Local Kubernetes for developers, in a VM or container driver |
| R1 Footprint | Lowest. Single binary. No Docker needed (uses its own containerd) | Medium. Needs Docker, plus the node container on top | Highest. Needs a driver (Docker / VM). Default start reserves 2 CPU / 2 GB |
| R2 Reboot | ✅ Installs as a `systemd` service, enabled at boot. Pods restart automatically | ⚠️ Depends on Docker restarting the node container. Not a design goal of Kind | ⚠️ Usually needs `minikube start` again after a reboot |
| R3 Storage | ✅ `local-path` StorageClass is built in (default) | ✅ `standard` (local-path) built in | ✅ `standard` (hostpath) built in |
| R4 ECR pull | ✅ containerd. Auth with `registries.yaml` or a refreshed pull secret | ✅ Possible, but credentials have to go into the node container | ✅ Possible, through an addon or a pull secret |
| R5 Automation | ✅ One command: `curl -sfL https://get.k3s.io \| sh -` (version pinned). Same script on VM and EC2 | ⚠️ Install Docker, then Kind, then a cluster config file | ⚠️ Install a driver, then Minikube, then `minikube start` |
| R6 HTTP entry point | ✅ `NodePort` works directly on the host's IP (our choice, see §3). ServiceLB could also bind a `LoadBalancer` Service to port 80 (not used) | ⚠️ Node ports must be mapped when the cluster is created (`extraPortMappings`) | ⚠️ Needs NodePort through the driver, `minikube tunnel` or port-forward |
| R7 DEV = PROD | ✅ Built for servers and edge nodes, so it suits both | ❌ Not intended for production use | ❌ Not intended for production use |
| R8 Excluded tools | ⚠️ Bundled Traefik is installed through K3s's internal Helm controller. We disable it (see Decision) | ✅ | ✅ |

## 3. Decision

**We use K3s, the same pinned version, in both DEV and PROD.**

Reasons, in short:
1. **Only option that is meant for a real single server.** It runs as a `systemd` service, so it survives the reboot test (R2) without manual steps.
2. **Smallest footprint** (R1). It needs no Docker, which leaves more RAM in the VM for Jenkins, Prometheus and Grafana, and keeps EC2 small and cheap.
3. **One install command for both environments** (R5, R7). Vagrant provisioning and EC2 user-data or the runbook use the same script, so DEV and PROD stay the same.
4. **Storage and the HTTP entry point work out of the box** (R3, R6): `local-path` for MySQL, and a plain Kubernetes `NodePort` on the host's IP.

Install settings (PROD, `terraform/user_data.sh.tftpl`, run once on first boot):
```bash
curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="v1.37.2+k3s1" \
  INSTALL_K3S_EXEC="--disable traefik --write-kubeconfig-mode 600 --node-name nexora-antares-prod" sh -
```
- `--disable traefik` means no Helm-installed ingress controller, which respects the §3.8 rule. We don't need an Ingress controller, because the entry point is a NodePort (below). K3s v1.37 still runs one built-in job, `helm-install-gateway-api-crd`, that installs only the Gateway API CRDs; nothing uses them.
- Before K3s starts, user data installs the kubelet **ECR credential provider** (`/var/lib/rancher/credentialprovider/`), so the node pulls from ECR with the instance role (§4).
- The K3s API (6443) stays closed in the security group (checked from outside on Day 3). Jenkins reaches it through an SSH tunnel (DR-3).
- **DEV difference (accepted):** DEV's `vagrant/provision.sh` installs K3s with `--write-kubeconfig-mode 644 --node-ip 192.168.56.50`, without a pinned version and with Traefik. The installed DEV version is the same (v1.37.2+k3s1). Traefik serves nothing in DEV (no Ingress objects). Mode 644 lets the `vagrant` user run `kubectl`; Jenkins uses its own copy (`/var/lib/jenkins/.kube/config`, mode 600). Pinning and disabling Traefik in DEV is tracked under RM-656445.

### Entry point (revised Tue 24 Nov 2026, D2-02.4)

**The frontend is exposed with a `NodePort` Service on a fixed port, `30080`.**

| | |
|---|---|
| DEV URL | `http://192.168.56.50:30080` (VirtualBox host-only network, so only the team workstation can reach it) |
| Exposed | only Service `opsflow-frontend` (`port 80` → container `8080`, `nodePort 30080`) |
| Not exposed | `opsflow-backend` and `opsflow-mysql` stay `ClusterIP` (MySQL never leaves the cluster, §5.3) |
| Routing | the frontend's nginx serves the SPA and proxies `/api/` and `/health/` to `opsflow-backend:8080`. One origin, so no CORS and no URL built into the image. `/metrics` returns 404 at the entry point (§5.3) |

Why NodePort:
- **Plain Kubernetes.** It needs no extra component (no Ingress controller, no ServiceLB), and it behaves the same in any distribution.
- **Fixed `nodePort: 30080`.** The URL stays the same when the Service is recreated, so evidence, smoke tests (D3-02) and monitoring targets don't change.
- **Simple to explain and to check.** `kubectl get svc` shows `80:30080/TCP`.

Alternatives rejected:
- **Ingress (Traefik):** needs the bundled Traefik, which we disable because K3s installs it through its Helm controller (§3.8).
- **`LoadBalancer` through ServiceLB on port 80** (this record's Day 1 plan): it works, but adds a K3s-specific `svclb` component, and port 80 would clash with any other component that wants it. The team preferred the plain Kubernetes option.
- **`kubectl port-forward`:** stops when the terminal closes, so it is not a running system for the daily review (§2.3).

**PROD (confirmed Day 3):** the same NodePort 30080 is used, so DEV = PROD (R7). Users open `http://<elastic-ip>:30080`. The security group (`terraform/security.tf`) allows **22 and 30080, plus 30091/30092 for the team Prometheus (DR-4), only from the approved source** (the office public IP as a /32, AWS Usage Guidelines §3.4). Port 80, 6443 and 3306 are not opened. The architecture diagram is updated to match (v2).

## 4. Consequences

**Positive**
- The same commands, manifests and behaviour in DEV and PROD.
- Reboot recovery is automatic. This feeds the RTO measured on Day 5.
- Less memory use than Kind or Minikube, so Jenkins and monitoring fit in the 8 GB VM.

**Negative / things we must handle**
- **ECR login tokens expire every 12 hours.** Decided Day 3: on PROD, the kubelet **ECR credential provider** (installed by user data) fetches short-lived tokens from the EC2 **instance role** whenever an image is pulled. No AWS keys and no image pull secret are stored on the server (Handbook §5.2). In DEV (outside AWS, no instance role), the pipeline refreshes an `ecr-pull` secret from the CI user on every run.
- **`local-path` storage is tied to one node and one disk.** That's fine for a single node, but MySQL data lives only on the VM disk or the EBS volume, so off-instance backups to S3 (DR-5) are essential.
- **Single node is a single point of failure.** This is accepted within budget and recorded in the Production Hardening Roadmap (v2 diagram).
- **K3s bundles extra components** (CoreDNS, metrics-server, local-path, ServiceLB). Every engineer must be able to explain them. We use CoreDNS, metrics-server and local-path. ServiceLB stays idle because no Service is of type `LoadBalancer`.
- **The entry point is on a non-standard port (30080).** Users must type the port. The PROD security group must allow 30080 instead of 80. Diagram v1 shows "HTTP :80" and must be updated (v2 at the latest).
- **A NodePort listens on every node interface.** In DEV that is harmless (host-only and NAT networks). In PROD only the security group protects it, so its rules are part of this decision (§5.3).

## 5. Evidence

**Commands run (on DEV VM and PROD EC2):**
```bash
k3s --version                      # pinned version
kubectl get nodes -o wide          # node Ready
free -m                            # host memory before / after K3s
systemctl status k3s --no-pager    # enabled + active
kubectl top node                   # node CPU / memory (metrics-server)
kubectl top pods -A                # per-pod usage
kubectl -n opsflow-dev get svc     # frontend NodePort 80:30080, backend/MySQL ClusterIP
sudo reboot   # then: time until node Ready + all pods Running
```

**Measured resource use** (DEV measured Tue 24 Nov 2026, PROD measured Wed 25 Nov 2026; K3s v1.37.2+k3s1 in both):

| Environment | Machine size | RAM used by K3s idle | RAM with OpsFlow running | CPU idle | Node Ready after reboot (s) |
|---|---|---|---|---|---|
| DEV VM | 4 vCPU / 7937 MiB (8 GB) | Host `free -m` used 1352 MiB, of which Jenkins 458 MiB, so about 894 MiB for OS + K3s. kube-system pods 60 MiB (08:07 UTC) | Host used 1995 MiB (+643 MiB). OpsFlow pods 514 MiB: MySQL 437, backend 2 × 35, frontend 2 × 4 (11:13 UTC) | Node 336m (8 %) before OpsFlow; 205m (5 %) with OpsFlow idle | 75 s from boot until all 5 OpsFlow pods Ready, no manual step (11:47:42 to 11:48:57 UTC) |
| PROD EC2 | t3.medium, 2 vCPU / 3836 MiB, 30 GB gp3 encrypted (3.2 GB used), us-east-1a | Host `free -m` used 741 MiB, 2858 MiB available; node (metrics-server) 1254 MiB; kube-system pods 184 MiB (11:43 UTC) | Measured after the first PROD deploy (Day 4). Expected from DEV: OpsFlow pods about 514 MiB, so about 2.3 GB stays available | Node 47m (2 %) | 54 s from the reboot command until all system pods Ready (40 s after boot), no manual step (11:38:20 to 11:39:14 UTC) |

Reading the numbers: with K3s, Jenkins and the full OpsFlow stack running, 5635 MiB of 7937 MiB is still available in DEV. That supports the footprint argument (R1, §3 point 2). MySQL is the largest workload (437 MiB of its 1 GiB limit). On PROD, K3s idles at 741 MiB host memory and 2 % CPU.

**PROD sizing (D3-04.1).** `t3.medium` (2 vCPU / 4 GiB), standard CPU credits. DEV shows about 0.9 GB for OS + K3s and 0.5 GB for OpsFlow, and MySQL may grow to its 1 GiB limit. `t3.small` (2 GiB) would leave no headroom; `t3.medium` leaves about 2 GiB free, which matches the AWS Usage Guidelines' advice that a medium is the practical minimum (§4.3). Root volume 30 GB gp3, encrypted, deleted on termination: OS, container images, the 2 Gi MySQL volume and logs (11 % used after install). Cost: t3.medium $0.0416/h + 30 GB gp3 $0.0033/h + Elastic IP $0.005/h, about **$0.05/h (about $1.20/day)**, recorded in `docs/cost-record.md`. The instance is stopped when idle per the runbook.

**Not done:** a Kind/Minikube side-by-side measurement. The footprint comparison in §2 relies on the tools' documented architecture; our own numbers cover K3s only.

## 6. Change history

| Date | Change | Ticket |
|---|---|---|
| 23 Nov 2026 | Draft: K3s chosen for DEV and PROD | #656649 |
| 24 Nov 2026 | Entry point changed from `LoadBalancer` (ServiceLB, port 80) to `NodePort` 30080; Day 2 provisioning status recorded | D2-02.4 / D2-02.6 |
| 24 Nov 2026 | DEV resource use measured (idle and with OpsFlow running) and reboot time recorded | #656583 |
| 25 Nov 2026 | **Final:** PROD built by Terraform and user data, measured, reboot recovery recorded; sizing justified; ECR authentication decided (credential provider); PROD entry point confirmed | #657142 |

---
*Draft by Team Antares, 23 Nov 2026. Revised 24 Nov 2026. Final 25 Nov 2026.*
