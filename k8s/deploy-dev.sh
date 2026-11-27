#!/usr/bin/env bash
# D2-02.3 - Deploys OpsFlow to the opsflow-dev namespace (Jenkins reuses this on Day 3, D3-02).
#   bash k8s/deploy-dev.sh
#   BACKEND_IMAGE=opsflow-antares-backend:abc1234 FRONTEND_IMAGE=opsflow-antares-frontend:abc1234 bash k8s/deploy-dev.sh
# Image names come from k8s/dev/images.env; environment variables with the same names win.
set -euo pipefail
cd "$(dirname "$0")/.."
NS=opsflow-dev
ROLLOUT_TIMEOUT="${ROLLOUT_TIMEOUT:-300s}"   # Jenkins raises it: the first pull of a new image from ECR is slow

# 1. Resolve image names (env var > images.env). The file is read as plain text, never executed;
#    tr strips Windows CR characters.
read_image() { tr -d '\r' < k8s/dev/images.env | sed -n "s/^$1=//p" | tail -n 1; }
BACKEND_IMAGE="${BACKEND_IMAGE:-$(read_image BACKEND_IMAGE)}"
FRONTEND_IMAGE="${FRONTEND_IMAGE:-$(read_image FRONTEND_IMAGE)}"
case "$BACKEND_IMAGE|$FRONTEND_IMAGE" in
  '|'*|*'|'|*'<TAG>'*|*:latest*)
    echo "ERROR: set real image tags in k8s/dev/images.env (not empty, no <TAG>, no :latest)" >&2; exit 1 ;;
esac
echo "backend : $BACKEND_IMAGE"
echo "frontend: $FRONTEND_IMAGE"

# 2. Namespace, Secrets, config
kubectl apply -f k8s/dev/00-namespace.yaml
bash scripts/create-dev-secrets.sh
kubectl apply -f k8s/dev/10-backend-config.yaml

# 3. MySQL init scripts from the repo (D2-03), once that work is merged
if [ -f k8s/mysql-init/03_app_user.sh ]; then
  kubectl -n "$NS" create configmap opsflow-db-init \
    --from-file=01_schema.sql=database/01_schema.sql \
    --from-file=02_seed.sql=database/02_seed.sql \
    --from-file=03_app_user.sh=k8s/mysql-init/03_app_user.sh \
    --dry-run=client -o yaml | kubectl apply -f -
  kubectl -n "$NS" label configmap opsflow-db-init app=opsflow-mysql team=antares env=dev --overwrite
fi

# 4. Workloads in file order: 20 MySQL -> 30 backend -> 40 frontend
for f in k8s/dev/[2-9]*.yaml; do
  [ -e "$f" ] || continue
  sed -e "s|__BACKEND_IMAGE__|${BACKEND_IMAGE}|g" \
      -e "s|__FRONTEND_IMAGE__|${FRONTEND_IMAGE}|g" "$f" | kubectl apply -f -
done

# 4b. kube-state-metrics for the team Prometheus (D4-04, DR-4). Cluster-wide objects, so applied here with the
#     DEV admin kubeconfig. On PROD it is applied once by an engineer (Jenkins has no cluster rights there, DR-3).
if [ -d monitoring/kube-state-metrics ]; then
  kubectl apply -f monitoring/kube-state-metrics/
fi

if [ -d monitoring/node-exporter ]; then
  kubectl apply -f monitoring/node-exporter/
fi

# 5. Wait until everything is up
if kubectl -n "$NS" get statefulset opsflow-mysql >/dev/null 2>&1; then
  kubectl -n "$NS" rollout status statefulset/opsflow-mysql --timeout=300s
  kubectl -n "$NS" rollout status deployment/opsflow-backend --timeout="$ROLLOUT_TIMEOUT"
else
  echo "WARNING: MySQL (D2-03) is not deployed yet - backend pods stay 0/1 (not Ready) until it is."
fi
if kubectl -n "$NS" get deployment opsflow-frontend >/dev/null 2>&1; then
  kubectl -n "$NS" rollout status deployment/opsflow-frontend --timeout="$ROLLOUT_TIMEOUT"
fi
kubectl -n "$NS" get pods -o wide
