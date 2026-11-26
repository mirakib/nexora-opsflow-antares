#!/usr/bin/env bash
# D4-01 / D4-02 - Deploys OpsFlow to PROD (namespace opsflow-prod). Run by Jenkins through the DR-3 tunnel
# with the namespace-scoped jenkins-deployer kubeconfig. Namespace, RBAC and Secrets come from the one-time
# bootstrap (k8s/prod-bootstrap + scripts/create-dev-secrets.sh opsflow-prod), never from here.
# Needs: BACKEND_IMAGE / FRONTEND_IMAGE pinned by digest (repo@sha256:...), APP_VERSION (e.g. 1.0.0).
set -euo pipefail
cd "$(dirname "$0")/.."
NS=opsflow-prod
ROLLOUT_TIMEOUT="${ROLLOUT_TIMEOUT:-600s}"
: "${BACKEND_IMAGE:?}" "${FRONTEND_IMAGE:?}" "${APP_VERSION:?}"
case "$BACKEND_IMAGE|$FRONTEND_IMAGE" in
  *@sha256:*'|'*@sha256:*) ;;
  *) echo "ERROR: PROD images must be pinned by digest (repo@sha256:...)" >&2; exit 1 ;;
esac

# DB initialisation scripts (not secret; same synthetic seed as DEV, separate database)
kubectl -n "$NS" create configmap opsflow-db-init \
  --from-file=01_schema.sql=database/01_schema.sql \
  --from-file=02_seed.sql=database/02_seed.sql \
  --from-file=03_app_user.sh=k8s/mysql-init/03_app_user.sh \
  --dry-run=client -o yaml | kubectl apply -f -
kubectl -n "$NS" label configmap opsflow-db-init app=opsflow-mysql team=antares env=prod --overwrite

for f in k8s/prod/[1-9]*.yaml; do
  sed -e "s|__BACKEND_IMAGE__|${BACKEND_IMAGE}|g" \
      -e "s|__FRONTEND_IMAGE__|${FRONTEND_IMAGE}|g" \
      -e "s|__APP_VERSION__|${APP_VERSION}|g" "$f" | kubectl apply -f -
done

kubectl -n "$NS" rollout status statefulset/opsflow-mysql   --timeout=300s
kubectl -n "$NS" rollout status deployment/opsflow-backend  --timeout="$ROLLOUT_TIMEOUT"
kubectl -n "$NS" rollout status deployment/opsflow-frontend --timeout="$ROLLOUT_TIMEOUT"
kubectl -n "$NS" get pods -o wide
