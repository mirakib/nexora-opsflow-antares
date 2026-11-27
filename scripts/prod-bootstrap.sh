#!/usr/bin/env bash
# D5-04.5 (#658174) - One-time PROD bootstrap after a (re)build, runbook section 9. Run ON the PROD instance as root,
# from the bundle copied by the runbook:  sudo KUBECONFIG=/etc/rancher/k3s/k3s.yaml bash /tmp/ob/scripts/prod-bootstrap.sh
# Creates everything the pipeline is not allowed to create (DR-3): namespace, jenkins-deployer RBAC and token,
# database Secrets (new random values), the MySQL backup CronJob (DR-5) and kube-state-metrics (DR-4).
set -euo pipefail
cd "$(dirname "$0")/.."
kubectl apply -f k8s/prod-bootstrap/00-namespace.yaml
kubectl apply -f k8s/prod-bootstrap/10-jenkins-deployer.yaml
bash scripts/create-dev-secrets.sh opsflow-prod
kubectl apply -f k8s/prod-bootstrap/20-mysql-backup.yaml
kubectl apply -f monitoring/kube-state-metrics/
kubectl -n kube-system rollout status deploy/kube-state-metrics --timeout=600s
kubectl apply -f monitoring/node-exporter/
kubectl -n kube-system rollout status daemonset/node-exporter --timeout=600s
kubectl -n opsflow-prod get serviceaccount,role,rolebinding,secret,cronjob
echo "PROD BOOTSTRAP DONE $(date -u +%FT%TZ)"
