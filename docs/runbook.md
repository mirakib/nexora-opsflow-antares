# OpsFlow operations runbook — v1 (Thu 26 Nov 2026)

Who may use it: any Team Antares engineer. Run every command from the **office network** (PROD allows only the
office public IP). Never paste keys or passwords into chat, Redmine or this file.

## 0. Access and where things live
| What | Where / how |
|---|---|
| DEV VM (Sujoy's PC) | `cd <repo>\vagrant; vagrant up; vagrant ssh` — OpsFlow DEV http://192.168.56.50:30080 |
| Jenkins | http://192.168.56.50:8080 (on Sujoy's PC; admin password: `sudo cat /etc/jenkins/admin.env` in the DEV VM) |
| Monitoring VM (Fahim's PC) | `cd <repo>\monitoring; vagrant up` — Prometheus http://192.168.56.60:9090, Grafana http://192.168.56.60:3000 |
| PROD | `ssh -i <your own key> ubuntu@23.20.55.236` — OpsFlow http://23.20.55.236:30080 |
| AWS CLI | your own IAM user, profile `nexora`: `$env:AWS_PROFILE="nexora"` |
| Terraform state | Sujoy's workstation only (`terraform\terraform.tfstate` + private backups). Only Sujoy runs `terraform apply` |
| PROD instance ID | `aws ec2 describe-instances --filters Name=tag:Name,Values=nexora-antares-prod-k3s Name=instance-state-name,Values=pending,running,stopping,stopped --query "Reservations[].Instances[].InstanceId" --output text` |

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

## 5. One-time PROD bootstrap (only after a full rebuild)
Run by an engineer with their own key, from the repository folder:
`scp -r k8s/prod-bootstrap scripts/create-dev-secrets.sh ubuntu@23.20.55.236:/tmp/` then
`ssh ubuntu@23.20.55.236 "sudo k3s kubectl apply -f /tmp/prod-bootstrap/ && sudo KUBECONFIG=/etc/rancher/k3s/k3s.yaml bash /tmp/create-dev-secrets.sh opsflow-prod; rm -rf /tmp/prod-bootstrap /tmp/create-dev-secrets.sh"`
Then rebuild the Jenkins credential `prod-kubeconfig` (DR-3) and apply kube-state-metrics (DR-4).

## Change history / tested by
| Date | Change | Author | Tested by (not the author) | Result |
|---|---|---|---|---|
| 26 Nov 2026 | v1: access, stop, start, release, bootstrap | Moshrekul Islam | <Fahim Ahmed> (§1 + §2 at <HH:MM>) | <OK / notes> |
