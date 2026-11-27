# OpsFlow operations runbook — v2 (Fri 27 Nov 2026)

Who may use it: any Team Antares engineer. Run every command from the **office network** (PROD allows only the
office public IP). Never paste keys or passwords into chat, Redmine or this file.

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
3. Check: `ssh -i <your key> ubuntu@23.20.55.236 "sudo k3s kubectl get nodes; sudo k3s kubectl -n opsflow-prod get pods"` → node `Ready`, every pod `1/1 Running`.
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
   If a stage fails: nothing after it runs; PROD keeps the previous version (rolling update with maxUnavailable 0).
   Never build an image for PROD by hand; never deploy to PROD with `kubectl` by hand.

## 4. Start / stop DEV and monitoring

- DEV (Sujoy's PC): `vagrant halt` / `vagrant up` in `vagrant\` (K3s, Jenkins start by themselves).
- Monitoring (Fahim's PC): `vagrant halt` / `vagrant up` in `monitoring\` (Prometheus, Grafana start by themselves).

## 5. One-time PROD bootstrap (admin, after a new instance)

Everything Jenkins is not allowed to create (DR-3): namespace, `jenkins-deployer` RBAC + token, database Secrets,
the MySQL backup CronJob (DR-5) and kube-state-metrics (DR-4). From the repository folder in **Git Bash** (or the DEV VM):

```bash
tar czf - k8s/prod-bootstrap monitoring/kube-state-metrics scripts/create-dev-secrets.sh scripts/prod-bootstrap.sh scripts/mysql-backup.sh | ssh -i <your key> ubuntu@23.20.55.236 'rm -rf /tmp/ob && mkdir -p /tmp/ob && tar xzf - -C /tmp/ob'
ssh -i <your key> ubuntu@23.20.55.236 'sudo KUBECONFIG=/etc/rancher/k3s/k3s.yaml bash /tmp/ob/scripts/prod-bootstrap.sh'
```

Expected last line: `PROD BOOTSTRAP DONE`. Then rebuild the Jenkins credential `prod-kubeconfig` (§9 step 6).

## 6. Roll back a release (PROD on a bad version)

**Signs:** Deploy PROD hangs at `rollout status`; a new pod stays `0/1`; `VERIFY FAILED`; OpsFlowDown alert.

1. Teams: "Rollback of v1.0.<bad> to v1.0.<good>". Merge freeze.
2. Jenkins → opsflow → Tags → the **running** bad build → **Abort**.
3. Jenkins → Tags → **`v1.0.<good>`** (the last version that passed on PROD) → **Build Now**.
   Resolve must print `REDEPLOY of earlier release v1.0.<good>`. Approval → **Promote to PROD**.
4. Wait for `VERIFY PASSED: opsflow-prod`. Check `curl http://23.20.55.236:30080/api/version` → the good version.
5. Revert the bad change on `main` with a PR (`git revert`), wait for green `main`. Lift the freeze.
6. Record start/end times in the rollback record. Typical duration: 3–5 min.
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

| Failure                                      | What recovers it                                                                                                                            | Expected time          | Check                                                                                             |
| -------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------- | ------------------------------------------------------------------------------------------------- |
| A pod dies                                   | ReplicaSet creates a new pod; readiness gates traffic                                                                                       | ~10–20 s               | `sudo k3s kubectl -n opsflow-prod get pods` all `1/1`                                             |
| MySQL pod restarts                           | StatefulSet, same volume; backend not Ready while the DB is down, **not restarted**                                                         | ~30–60 s               | `curl …/health/ready` → `database connected`                                                      |
| Instance reboots                             | systemd starts K3s, K3s starts all pods                                                                                                     | ~1–3 min               | §2 checks                                                                                         |
| AWS hardware fault                           | alarm `nexora-antares-prod-auto-recover` recovers the instance (same ID, IP, volume) and **e-mails the team** (SNS `nexora-antares-alerts`) | minutes                | EC2 console: instance `running`, status checks 2/2                                                |
| E-mail "ALARM: nexora-antares-prod-cpu-high" | CPU > 80 % for 15 min                                                                                                                       | —                      | Grafana CPU/latency panels; `sudo k3s kubectl top pods`; scale out (§10) if the load is real      |
| Instance or volume lost                      | §9 rebuild + restore                                                                                                                        | see resilience results | §9                                                                                                |
| OpsFlowDown alert firing                     | find which tier is down                                                                                                                     | —                      | `sudo k3s kubectl -n opsflow-prod get pods`; `… logs deploy/opsflow-backend --tail=20`; §2 checks |

Run by an engineer with Terraform rights (only Sujoy applies). Write the time after each step.

1. **If PROD still answers:** create a marker order, take a backup and **note its file name**
   (§7 `now`). If PROD is gone, take the newest file from §7 `list` _before_ step 3.
2. `cd terraform; terraform plan -replace=aws_instance.prod -out=tfplan` (or the planned change, e.g. a CIDR change
   with `-replace=aws_internet_gateway.main`). Read the plan: only the instance and network resources may be replaced. Then `terraform apply tfplan`.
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

| Date        | Section                  | Run by          | Result   | Deviations    |
| ----------- | ------------------------ | --------------- | -------- | ------------- |
| 27 Nov 2026 | §9 Rebuild               | Sujoy Sadhu     | <passed> | <none / list> |
| 27 Nov 2026 | §7 Restore (test target) | Moshrekul Islam | <passed> | <none / list> |
| 27 Nov 2026 | §1–§2 Stop/start PROD    | <name>          | <passed> | <…>           |

## Automatic application rollback (#65839)

DEV runs its normal deployment and verification stages. A failure stops the build for investigation. For PROD, Jenkins locks deployment and verification across release builds. It verifies the current application, saves the backend ConfigMap and both pod templates, then deploys. A failed rollout or verification triggers restoration in the same build. Look for `AUTOMATIC ROLLBACK VERIFIED` and the restored digests. The attempted release stays failed. A first deployment has no baseline. Database and storage recovery follow their own procedures.

If recovery fails, inspect the failing command and pod events. For PROD use the earlier-release procedure in section 6 after addressing the cause. Record the build URL, UTC failure and recovery times, both digests and probe evidence on #65839.
