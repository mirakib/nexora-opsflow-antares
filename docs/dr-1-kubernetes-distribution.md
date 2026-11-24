# DR-1 — Kubernetes distribution for DEV and PROD

| | |
|---|---|
| **Status** | **Draft** (Day 1, Mon 23 Nov 2026) · measured on Day 2 · final on Day 3 |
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
| R6 | OpsFlow is reachable on HTTP from the host (DEV) and from approved IPs (PROD) (§3.2, §5.3). **Team decision: no Ingress, access through a NodePort** | The cluster must expose a NodePort on the node's IP without extra tools |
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
| R6 NodePort access | ✅ NodePort is reachable directly on the VM / EC2 IP (the node is the host) | ⚠️ The node is a Docker container, so the NodePort must be mapped to the host when the cluster is created (`extraPortMappings`) | ⚠️ Reachable on the Minikube IP. With the Docker driver it needs `minikube service` or a tunnel |
| R7 DEV = PROD | ✅ Built for servers and edge nodes, so it suits both | ❌ Not intended for production use | ❌ Not intended for production use |
| R8 Excluded tools | ⚠️ Bundled Traefik is installed through K3s's internal Helm controller. We disable it (see Decision) | ✅ | ✅ |

## 3. Decision

**We use K3s, the same pinned version, in both DEV and PROD.**

Reasons, in short:
1. **Only option that is meant for a real single server.** It runs as a `systemd` service, so it survives the reboot test (R2) without manual steps.
2. **Smallest footprint** (R1). It needs no Docker, which leaves more RAM in the VM for Jenkins, Prometheus and Grafana, and keeps EC2 small and cheap.
3. **One install command for both environments** (R5, R7). Vagrant provisioning and EC2 user-data or the runbook use the same script, so DEV and PROD stay the same.
4. **Storage and NodePort access work out of the box** (R3, R6). `local-path` is built in, and because K3s runs directly on the VM / EC2, a NodePort is reachable on the machine's own IP with no port mapping.

Install settings we plan to use (to confirm on Day 2):
```bash
curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="<pinned-version>" sh -s - \
  --disable traefik \
  --disable servicelb \
  --write-kubeconfig-mode 600
```
- **No Ingress (team decision).** `--disable traefik` removes the bundled Ingress controller, which K3s installs through Helm (§3.8 excludes Helm). `--disable servicelb` removes the LoadBalancer helper, because we don't need it.
- **The frontend is exposed with a NodePort Service on a fixed port, `30080`**, in both DEV and PROD:
  ```yaml
  apiVersion: v1
  kind: Service
  metadata:
    name: frontend
    namespace: opsflow
  spec:
    type: NodePort
    selector:
      app: frontend
    ports:
      - port: 80          # service port inside the cluster
        targetPort: 80    # container port (confirm from the OpsFlow README)
        nodePort: 30080   # fixed, so the security group rule never changes
  ```
  - DEV URL: `http://192.168.56.10:30080`
  - PROD URL: `http://<EC2 public IP>:30080`. The security group allows **TCP 30080 from approved IPs only** (§5.3).
- The backend and MySQL stay `ClusterIP` (internal only). The frontend reaches the backend inside the cluster.
- The K3s API (6443) stays closed in the security group. Jenkins reaches it through an SSH tunnel (DR-3).

## 4. Consequences

**Positive**
- The same commands, manifests and behaviour in DEV and PROD.
- NodePort keeps networking simple: one fixed port, no Ingress controller, no extra tools to explain.
- Reboot recovery is automatic. This feeds the RTO measured on Day 5.
- Less memory use than Kind or Minikube, so Jenkins and monitoring fit in the 8 GB VM.

**Negative / things we must handle**
- **ECR login tokens expire every 12 hours.** PROD needs a refresh, either a CronJob or systemd timer that runs `aws ecr get-login-password` with the EC2 IAM role and updates the pull secret, or `registries.yaml`. This will be designed on Day 3–4.
- **`local-path` storage is tied to one node and one disk.** That's fine for a single node, but MySQL data lives only on the VM disk or the EBS volume, so off-instance backups to S3 (DR-5) are essential.
- **Single node is a single point of failure.** This is accepted within budget and recorded in the Production Hardening Roadmap (v2 diagram).
- **K3s bundles extra components** (CoreDNS, metrics-server, local-path). Every engineer must be able to explain them.
- **NodePort trade-offs:** users must type the port (`:30080`), and there is no path-based routing or TLS at the edge. This is acceptable for this project, and Ingress or a load balancer can be listed in the hardening roadmap.
- **NodePort range is 30000–32767.** Port `30080` must be opened in the PROD security group, and never port 80 or the whole range.

## 5. Evidence

> Draft: measurements are filled in on Day 2, after D1-05 (DEV VM) and the first PROD instance exist.

**Commands we will run (on DEV VM and PROD EC2):**
```bash
k3s --version                      # pinned version
kubectl get nodes -o wide          # node Ready
kubectl get svc -n opsflow         # frontend = NodePort 30080, backend/mysql = ClusterIP
curl -I http://<node-ip>:30080     # OpsFlow answers on the NodePort
free -m                            # host memory before / after K3s
systemctl status k3s --no-pager    # enabled + active
kubectl top node                   # node CPU / memory (metrics-server)
kubectl top pods -A                # per-pod usage
sudo reboot   # then: time until node Ready + all pods Running
```

**Measured resource use (to fill in):**

| Environment | Machine size | RAM used by K3s idle | RAM with OpsFlow running | CPU idle | Node Ready after reboot (s) |
|---|---|---|---|---|---|
| DEV VM | 4 vCPU / 8 GB (TBC) | TBD | TBD | TBD | TBD |
| PROD EC2 | `<instance type>` | TBD | TBD | TBD | TBD |

**Optional comparison (if time allows on Day 2):** install Kind in a throw-away VM and record the same `free -m` and `docker stats` numbers, so the footprint claim is backed by our own data.

---
*Draft by Team Antares, 23 Nov 2026. Final version due Day 3.*
