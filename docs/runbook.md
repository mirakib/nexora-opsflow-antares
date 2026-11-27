# OpsFlow operator runbook — Team Antares

## First run on a new workstation

OpsFlow manages orders and inventory. React serves the user interface, the Node.js API handles requests, and MySQL stores the data. For a private demonstration, follow the local DEV route below. For the existing team service, start with sections 2 and 4. Section 9 replaces a server and is only for a recovery window.

**Windows Git Bash:** install Git, VirtualBox and Vagrant, enable virtualization, and allow 4 CPUs and 8 GB for DEV. Use your authorized GitHub account to clone the private repository. Run these in the directory where you want the checkout:

```bash
git clone https://github.com/mirakib/nexora-opsflow-antares.git
cd nexora-opsflow-antares/vagrant
vagrant up
vagrant ssh
```

**Fresh private DEV VM:** the repository is mounted at /workspace. Run the block below there. On the existing shared DEV VM use the Jenkins main job instead to preserve the release baseline.

```bash
cd /workspace
export KUBECONFIG=/home/vagrant/.kube/config
kubectl get nodes
(
  set -euo pipefail
  rev=$(git -c safe.directory=/workspace rev-parse --short=7 HEAD)
  export BACKEND_IMAGE=opsflow-antares-backend:$rev
  export FRONTEND_IMAGE=opsflow-antares-frontend:$rev
  sudo docker build -t "$BACKEND_IMAGE" ./backend
  sudo docker build -t "$FRONTEND_IMAGE" ./frontend
  sudo docker save "$BACKEND_IMAGE" "$FRONTEND_IMAGE" | sudo k3s ctr images import -
  bash k8s/deploy-dev.sh
  bash scripts/verify-env.sh opsflow-dev http://192.168.56.50:30080 "$BACKEND_IMAGE" "$FRONTEND_IMAGE"
)
```

Wait for verification to pass. Open http://192.168.56.50:30080 on the same Windows host. Browse products, create a synthetic order and retain its code. In the VM run:

```bash
curl -fsS http://192.168.56.50:30080/health/ready
kubectl -n opsflow-dev get deployments,statefulsets,pvc
```

Expect database connected, both application Deployments 2/2, MySQL 1/1 and its PVC Bound. For image pull errors compare the Deployment image with `sudo k3s ctr images list`. For readiness failures inspect pod events, backend logs and the MySQL service. Keep the PVC during diagnosis.

## Moving from the local demo to the shared platform

1. **Day 1 — access.** Obtain team repository access, your own SSH identity and authorized AWS profile. Use a ticket branch, refs #ID in commits, a non-author review and a merge commit. Use synthetic data. Keep credentials, kubeconfigs, state, binary plans and private variables outside Git and evidence attachments.
2. **Day 2 — DEV.** The DEV VM hosts K3s and Jenkins. Jenkins provisions from jenkins/plugins.txt and jenkins/casc.yaml. Host-only addresses are reachable from their respective host PCs. Access Jenkins at http://192.168.56.50:8080 on the DEV host.
3. **Day 3 — AWS.** From Windows Git Bash at repo root run the preflight below. Use us-east-1, Team=t02-antares, approved office CIDRs and the issued IAM boundary. Budget is $10. Keep VPC 10.12.0.0/16 and subnet 10.12.1.0/24 per the instructor. Copy terraform/terraform.tfvars.example only if local tfvars is absent. Fill the actual region, network, owner, admin and tunnel public keys and recipient addresses. The team backend must already exist and contain the expected resources. A state or lock 403 requires correcting identity or access before proceeding. Only Sujoy applies a reviewed plan.
4. **Day 4 — promotion.** Bootstrap a new cluster using section 5. Add the credentials below. In the Jenkins OpsFlow multibranch job scan the repo. A main build tests, builds, scans, pushes to ECR, deploys DEV and verifies it. Promote its verified commit by tag using section 3. DEV failures stop promotion. On PROD the EC2 role pulls the images.
5. **Day 5 — operations.** Use sections 6–10 for failures, backups, restore and scaling. Record UTC times, exact build links and observed data. Attach sanitized evidence to Redmine and request engineering lead verification. During freeze follow the authorized stop/start procedure. The cost record describes post-review cleanup.

```bash
export AWS_PROFILE=nexora AWS_REGION=us-east-1 AWS_PAGER=""
aws sts get-caller-identity --query Arn --output text
terraform -chdir=terraform init
terraform -chdir=terraform validate
terraform -chdir=terraform state list
```

In Jenkins → Manage Jenkins → Credentials → System → Global, use these IDs exactly. Obtain secret values through the authorized team handover.

| ID                | Kind and use                                                                                                                                          |
| ----------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------- |
| github-deploy-key | SSH username with private key for git. Register the matching public key as a read-only repo deploy key. Verify the GitHub host key on the Jenkins VM. |
| aws-jenkins       | Username with password. Use the Terraform-managed CI user's access key ID and secret.                                                                 |
| prod-tunnel-ssh   | SSH username with private key for jenkins-tunnel. Match its public key to the Terraform tunnel input.                                                 |
| prod-kubeconfig   | Secret file for jenkins-deployer in opsflow-prod, using https://127.0.0.1:16443. Refresh after cluster replacement (§9).                              |

If Jenkins reports “No such DSL method 'lock'”, confirm lockable-resources is in jenkins/plugins.txt and run `vagrant provision` from the DEV workstation's vagrant folder while Jenkins is idle. This restarts Jenkins. Confirm the plugin is active before retrying the tag. A tag uses the Jenkinsfile from its own commit. Check the tagged PROD manifest for a deliberate DB_PORT=3307 drill before choosing a release.

**Monitoring first install, on Fahim's workstation:** open Git Bash in the repo, run `cd monitoring`, then `test -f .env || cp .env.example .env`. Edit .env with DEV_HOST set to Sujoy's office LAN address and PROD_HOST set to the PROD Elastic IP. Run `vagrant up`. After changing targets run `vagrant provision`. Allow the monitoring host through the DEV firewall for the configured forwarded ports 30091–30093. Check each configured target and environment label at http://192.168.56.60:9090/targets and open Grafana on port 3000. Verify Grafana alert transitions and SNS email receipts separately.

**Verification on the existing installation:** the DEV node reported Ready, both DEV deployments were 2/2 Ready and up-to-date, and DEV and PROD readiness returned database connected. A clean installation, new AWS provisioning and an independent operator walkthrough still require separate validation. A readiness response alone cannot establish that every PROD pod runs the intended release.

## 0. Access and where things live

| What                       | Where / how                                                                                                                                                                                                        |
| -------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| DEV VM (Sujoy's PC)        | `cd <repo>\vagrant; vagrant up; vagrant ssh` — OpsFlow DEV http://192.168.56.50:30080                                                                                                                              |
| Jenkins                    | http://192.168.56.50:8080 (on Sujoy's PC; admin password: `sudo cat /etc/jenkins/admin.env` in the DEV VM)                                                                                                         |
| Monitoring VM (Fahim's PC) | `cd <repo>\monitoring; vagrant up` — Prometheus http://192.168.56.60:9090, Grafana http://192.168.56.60:3000                                                                                                       |
| PROD                       | `ssh -i <your own key> ubuntu@23.20.55.236` — OpsFlow http://23.20.55.236:30080                                                                                                                                    |
| AWS CLI                    | your own IAM user, profile `nexora`: `$env:AWS_PROFILE="nexora"`                                                                                                                                                   |
| Terraform state            | S3 bucket `nexora-antares-tfstate-a0cd33`, key `prod/terraform.tfstate` (versioned, encrypted, locked with `use_lockfile`). Only Sujoy runs `terraform apply` (AP #657788)                                         |
| PROD instance ID           | `aws ec2 describe-instances --filters Name=tag:Name,Values=nexora-antares-prod-k3s Name=instance-state-name,Values=pending,running,stopping,stopped --query "Reservations[].Instances[].InstanceId" --output text` |

## 1. Stop PROD (evenings if the team agrees; weekend after the freeze)

1. Tell the team chat: "Stopping PROD".
2. `aws ec2 stop-instances --instance-ids <id>`
3. Check: `aws ec2 describe-instances --instance-ids <id> --query "Reservations[0].Instances[0].State.Name" --output text` → `stopped` (≈ 1 min).
4. Add a line to `docs/cost-record.md` (time, who).
   Note: EBS and the Elastic IP are still charged while stopped (≈ $0.008/h).

## 2. Start PROD

1. `aws ec2 start-instances --instance-ids <id>`; wait until the state is `running` (≈ 1 min).
2. Wait ≈ 2 minutes. K3s and all pods start **by themselves** (reboot test: 54 s; no manual step).
3. Check: `ssh -i <your key> ubuntu@23.20.55.236 "sudo k3s kubectl get nodes; sudo k3s kubectl -n opsflow-prod get pods"` → node `Ready`, all application pods Ready (completed backup Jobs are normal).
4. Check: `curl http://23.20.55.236:30080/health/ready` → `{"status":"ready","database":"connected"}`.
5. If a pod is not Running after 5 minutes: `sudo k3s kubectl -n opsflow-prod describe pod <pod>` and tell the team.

## 3. Release a new version to PROD (DR-3)

1. Merge the change to `main` through a reviewed PR (merge commit). Wait for the **green** `main` run in Jenkins (DEV deployed and verified).
2. Announce a **merge freeze** in the team chat.
3. `git checkout main; git pull; git log -1 --format="%h %s"` → must equal the commit of that green run (`Checked out commit …`).
4. `git tag -a v1.0.<n> -m "<what changed> (refs #<ticket>)"; git push origin v1.0.<n>`
5. Jenkins → opsflow → **Tags** → `v1.0.<n>` (Build Now if it did not start). Read the digests in **Resolve**, click **Promote to PROD** at **Approval**.
6. Wait for `VERIFY PASSED: opsflow-prod`. Lift the merge freeze.
7. Write `docs/release-v1.0.<n>.md` (tag, commit, digests, DEV run, PROD run, approver).
   If deployment fails, check the console and section 6. Old pods may still answer during a partial rollout.
   Never build an image for PROD by hand; never deploy to PROD with `kubectl` by hand.

## 4. Start / stop DEV and monitoring

- DEV (Sujoy's PC): `vagrant halt` / `vagrant up` in `vagrant\` (K3s, Jenkins start by themselves).
- Monitoring (Fahim's PC): `vagrant halt` / `vagrant up` in `monitoring\` (Prometheus, Grafana start by themselves).

## 5. One-time PROD bootstrap (admin, after a new instance)

Everything Jenkins is not allowed to create (DR-3): namespace, `jenkins-deployer` RBAC + token, database Secrets,
the MySQL backup CronJob (DR-5) and kube-state-metrics (DR-4). From the repository folder in **Git Bash** (or the DEV VM):

```bash
tar czf - k8s/prod-bootstrap monitoring/kube-state-metrics monitoring/node-exporter scripts/create-dev-secrets.sh scripts/prod-bootstrap.sh scripts/mysql-backup.sh | ssh -i <your key> ubuntu@23.20.55.236 'rm -rf /tmp/ob && mkdir -p /tmp/ob && tar xzf - -C /tmp/ob'
ssh -i <your key> ubuntu@23.20.55.236 'sudo KUBECONFIG=/etc/rancher/k3s/k3s.yaml bash /tmp/ob/scripts/prod-bootstrap.sh'
```

Expected last line: `PROD BOOTSTRAP DONE`. Then rebuild the Jenkins credential `prod-kubeconfig` (§9 step 6).

## 6. Roll back a release (PROD on a bad version)

**Signs:** Deploy PROD hangs at `rollout status`; a new pod stays `0/1`; `VERIFY FAILED`; OpsFlowDown alert.

1. Teams: "Rollback of v1.0.<bad> to v1.0.<good>". Merge freeze.
2. Jenkins → opsflow → Tags → the bad build → Console Output. Let automatic rollback finish. Use manual recovery if it fails or the older pipeline has stopped.
3. Jenkins → Tags → **`v1.0.<good>`** (the last version that passed on PROD) → **Build Now**.
   Resolve must print `REDEPLOY of earlier release v1.0.<good>`. Approval → **Promote to PROD**.
4. Wait for `VERIFY PASSED: opsflow-prod`. Check `curl http://23.20.55.236:30080/api/version` → the good version.
5. Revert the bad change on `main` with a PR (`git revert`), wait for green `main`. Lift the freeze.
6. Record start/end times in the rollback record. Measure elapsed time using the console timestamps.
   **Emergency only (Jenkins unavailable):** `ssh … "sudo k3s kubectl -n opsflow-prod rollout undo deployment/opsflow-backend"`
   (and/or `opsflow-frontend`). Then redeploy the good tag through Jenkins as soon as it is back.

## 7. Backup and restore (DR-5)

- Backups run every 15 min by themselves: `s3://nexora-antares-prod-backup-a0cd33/mysql/`. Check:
  `aws s3 ls s3://nexora-antares-prod-backup-a0cd33/mysql/ | tail -3` (newest must be < 15 min old).
- Copy the tool bundle to PROD (§5, first command), then run on PROD with
  `ssh -i <your key> ubuntu@23.20.55.236 'sudo KUBECONFIG=/etc/rancher/k3s/k3s.yaml bash /tmp/ob/scripts/mysql-backup.sh <command>'`:
  | Command | Does |
  |---|---|
  | `now` | one backup immediately; prints the file name |
  | `list` | backups in S3, newest last |
  | `target-up` | empty test MySQL in namespace `opsflow-restore-test` |
  | `restore opsflow-restore-test <file>` | test restore (never touches PROD) |
  | `verify <namespace> ['<customer>']` | row counts, newest orders, orders of a customer |
  | `target-down` | delete the test namespace |
  | `restore opsflow-prod <file>` | **overwrites PROD data**: only after a rebuild or a confirmed data loss, with the team's OK |
- Always restore a **named file**. After a rebuild, `latest` may be a backup of the empty new database.

## 8. Recovery from failures (what happens by itself, what to check)

| Failure                                      | What recovers it                                                                                                                                                            | Expected time          | Check                                                                                             |
| -------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------- | ------------------------------------------------------------------------------------------------- |
| A pod dies                                   | ReplicaSet creates a new pod; readiness gates traffic                                                                                                                       | ~10–20 s               | `sudo k3s kubectl -n opsflow-prod get pods` all `1/1`                                             |
| MySQL pod restarts                           | StatefulSet, same volume; backend not Ready while the DB is down, **not restarted**                                                                                         | ~30–60 s               | `curl …/health/ready` → `database connected`                                                      |
| Instance reboots                             | systemd starts K3s, K3s starts all pods                                                                                                                                     | ~1–3 min               | §2 checks                                                                                         |
| AWS hardware fault                           | alarm `nexora-antares-prod-auto-recover` recovers the instance (same ID, IP, volume) and sends an SNS notification to confirmed subscriptions (SNS `nexora-antares-alerts`) | minutes                | EC2 console: instance `running`, status checks 2/2                                                |
| E-mail "ALARM: nexora-antares-prod-cpu-high" | CPU > 80 % for 15 min                                                                                                                                                       | —                      | Grafana CPU/latency panels; `sudo k3s kubectl top pods`; scale out (§10) if the load is real      |
| Instance or volume lost                      | §9 rebuild + restore                                                                                                                                                        | see resilience results | §9                                                                                                |
| OpsFlowDown alert firing                     | find which tier is down                                                                                                                                                     | —                      | `sudo k3s kubectl -n opsflow-prod get pods`; `… logs deploy/opsflow-backend --tail=20`; §2 checks |

## 9. Rebuild PROD from scratch (instance or data lost) — timed procedure

Run by an engineer with Terraform rights (only Sujoy applies). Write the time after each step.

1. **If PROD still answers:** create a marker order, take a backup and **note its file name**
   (§7 `now`). If PROD is gone, take the newest file from §7 `list` _before_ step 3.
2. From the repository root, run `terraform -chdir=terraform plan -replace=aws_instance.prod -out=tfplan`. Review the plan and confirm that only the PROD instance is replaced, with related updates such as the Elastic IP association and alarm references. Stop if the plan touches the VPC, subnet, gateway, or unrelated resources. Apply the reviewed plan using `terraform -chdir=terraform apply tfplan`.
3. Remove the old host key for you **and** Jenkins (DEV VM):
   `ssh-keygen -R 23.20.55.236; sudo -u jenkins ssh-keygen -R 23.20.55.236 -f /var/lib/jenkins/.ssh/known_hosts`
4. Wait until user data is finished: `sudo grep "BOOTSTRAP DONE" /var/log/opsflow-bootstrap.log` on PROD (≈ 3–5 min).
5. §5 bootstrap (bundle + `prod-bootstrap.sh`).
6. New kubeconfig for Jenkins: build it as in DR-3 (token from Secret `jenkins-deployer-token`, CA from
   `/etc/rancher/k3s/k3s.yaml`, server `https://127.0.0.1:16443`), then Jenkins → Credentials → `prod-kubeconfig` → Update → replace the file.
   Delete the temporary file.
7. Jenkins → Tags → the current release `v1.0.<n>` → **Build Now** (Resolve: `REDEPLOY`) → approve → `VERIFY PASSED`.
8. §7 `restore opsflow-prod <file from step 1>`, then `verify opsflow-prod '<marker customer>'`.
9. Checks: 6443 and 3306 closed from the office; alarms on the new instance ID; Prometheus 6 targets UP; OpsFlowDown resolved.
10. Record T0 (apply) … T-end (data verified) = RTO; data written after the backup = RPO.

## 10. Scale a workload

`ssh … "sudo k3s kubectl -n opsflow-prod scale deploy/opsflow-backend --replicas=4"` → check `get deploy` and
`sudo k3s kubectl top pods`. Back: `--replicas=2`. The next release resets it to 2 (the manifests say 2).

## Tested by (non-author runs)

| Date        | Section                  | Run by                        | Result              | Deviations              |
| ----------- | ------------------------ | ----------------------------- | ------------------- | ----------------------- |
| 27 Nov 2026 | §9 Rebuild               | Sujoy Sadhu                   | See recovery record | See test deviations     |
| 27 Nov 2026 | §7 Restore (test target) | Moshrekul Islam               | See recovery record | See test deviations     |
| 27 Nov 2026 | §1–§2 Stop/start PROD    | Awaiting independent operator | Pending             | Record observed results |

## Automatic application rollback (#658396)

DEV runs its normal deployment and verification stages. A failure stops the build for investigation. For PROD, Jenkins locks deployment and verification across release builds. It verifies the current application, saves the backend ConfigMap and both pod templates, then deploys. A failed rollout or verification triggers restoration in the same build. Look for `AUTOMATIC ROLLBACK VERIFIED` and the restored digests. The attempted release stays failed. A first deployment has no baseline. Database and storage recovery follow their own procedures.

If recovery fails, inspect the failing command and pod events. For PROD use the earlier-release procedure in section 6 after addressing the cause. Record the build URL, UTC failure and recovery times, both digests and probe evidence on #658396.
