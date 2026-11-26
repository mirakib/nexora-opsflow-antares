



# DR-3 — How Jenkins reaches and deploys to PROD securely

| | |
|---|---|
| **Status** | **Accepted** (Thu 26 Nov 2026) |
| **Team** | Antares (T02) |
| **Redmine** | refs #657472 (story #657440) |
| **Related** | DR-1 (K3s, NodePort 30080), DR-2 (digests), `terraform/user_data.sh.tftpl`, `k8s/prod-bootstrap/`, `Jenkinsfile` |

## 1. Context
Jenkins runs in the DEV VM on a team workstation (private network, not reachable from the internet). PROD is a
single K3s node on EC2 in us-east-1. The Kubernetes API (6443) must never be public (Handbook 5.3, AWS Usage
Guidelines 3.4). A release must promote the image DEV verified (same digest), after a person approves (Handbook 3.4).

## 2. Options considered
| Option | For | Against |
|---|---|---|
| (a) Open 6443 to the approved source | Simplest | Puts the Kubernetes API on the internet (even if filtered) |
| **(b) SSH tunnel to 127.0.0.1:6443 with a restricted user** | No new open port; reuses the already approved SSH; least privilege twice | Jenkins holds an SSH key and a kubeconfig |
| (c) Pull-based agent inside PROD | No inbound access | Extra component in PROD; GitOps tools such as Argo CD are excluded (3.8) |
| (d) AWS SSM port forwarding | No SSH port at all | Jenkins would need AWS rights for SSM; more moving parts |

## 3. Decision
**(b) SSH tunnel.**
- Only for the stages *Deploy PROD* and *Verify PROD*, Jenkins opens
  `ssh -L 16443:127.0.0.1:6443 jenkins-tunnel@<Elastic IP>` and closes it afterwards.
- `jenkins-tunnel` is created by EC2 user data. It has **no shell** (`/usr/sbin/nologin`), and its `authorized_keys`
  line is `restrict,port-forwarding,permitopen="127.0.0.1:6443"`: it can only forward to the local API.
- `kubectl` authenticates as ServiceAccount **`jenkins-deployer`**: a Role limited to workloads in
  `opsflow-prod`; **no access to Secrets, no other namespace, no cluster-wide rights**.
- The SSH key and the kubeconfig live only in the Jenkins credential store (`prod-tunnel-ssh`, `prod-kubeconfig`).
- Security group unchanged: SSH 22 only from the office public IP /32; **6443 closed**.
- Every engineer reaches PROD with their **own** SSH key (`extra_admin_public_keys`); no shared key.
- Promotion = release tag `v1.0.x` → digest check against DEV → **manual approval** → ECR retag (no rebuild) →
  deploy → automated verification (`scripts/verify-env.sh`).

## 4. Consequences
+ No new public port; least privilege at SSH level and at Kubernetes level.
+ PROD is verified by the same script as DEV.
− The office public IP must stay the approved source; if it changes, `approved_cidrs` is updated and re-applied.
− The ServiceAccount token is long-lived: rotate it by deleting the Secret `jenkins-deployer-token`, letting
  Kubernetes recreate it (re-apply the bootstrap) and updating the Jenkins credential.
− Admin bootstrap steps (namespace, RBAC, Secrets) stay manual and are documented in the runbook.

## 5. Evidence (25–26 Nov 2026)
- Security group: only 22/30080/30091/30092 from 119.148.18.62/32; `Test-NetConnection 6443` → False.
- Tunnel restrictions: shell refused, forward to 3306 refused, Secrets and kube-system **Forbidden** for jenkins-deployer.
- Release run `v1.0.0`: Resolve → Approval → Promote → Deploy PROD → Verify PROD passed (link in the release record).
