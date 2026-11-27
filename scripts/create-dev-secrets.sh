#!/usr/bin/env bash
# D2-02.2 - Creates the DEV database Secrets once, inside the cluster.
# Values are generated here and never written to Git, a file, or the console.
# Safe to re-run: a Secret is created only if it is missing, because MySQL keeps the
# first password in its data volume (a new password would break the backend).
set -euo pipefail
NS="${1:-opsflow-dev}"          # usage: create-dev-secrets.sh [namespace]   (opsflow-prod on PROD)
gen() { openssl rand -base64 32 | tr -d '=+/'; }

# MySQL root password - only the MySQL pod gets this one
if ! kubectl -n "$NS" get secret opsflow-mysql-root >/dev/null 2>&1; then
  kubectl -n "$NS" create secret generic opsflow-mysql-root \
    --from-literal=MYSQL_ROOT_PASSWORD="$(gen)"
  echo "created secret opsflow-mysql-root"
fi

# Least-privilege application user - the backend gets only this one
if ! kubectl -n "$NS" get secret opsflow-db-app >/dev/null 2>&1; then
  kubectl -n "$NS" create secret generic opsflow-db-app \
    --from-literal=DB_USER=opsflow_app \
    --from-literal=DB_PASSWORD="$(gen)"
  echo "created secret opsflow-db-app"
fi

kubectl -n "$NS" label secret opsflow-mysql-root opsflow-db-app \
    app=opsflow team=antares env="${NS#opsflow-}" --overwrite >/dev/null   # env=dev or env=prod
echo "secrets present in $NS (values not shown)"
