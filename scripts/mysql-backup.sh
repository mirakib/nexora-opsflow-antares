#!/usr/bin/env bash
# D5-03 (#657656, #657658) - MySQL backup and restore helpers for PROD (DR-5). Run ON the PROD instance as root:
#   sudo KUBECONFIG=/etc/rancher/k3s/k3s.yaml bash mysql-backup.sh <command>
# Commands:
#   now                         run one backup immediately (a Job made from the CronJob) and show its log
#   list                        list the backups in S3 (newest last)
#   target-up                   create the controlled restore target: namespace opsflow-restore-test with an empty MySQL
#   restore <ns> <file|latest>  restore a backup from S3 into the MySQL of <ns> (opsflow-restore-test or opsflow-prod)
#   verify <ns> [customer]      row counts, newest orders, and the orders of <customer> in <ns>
#   target-down                 delete the restore target
# Passwords are read inside the pods from Kubernetes Secrets; nothing secret is printed.
set -euo pipefail
BUCKET="${BUCKET:-nexora-antares-prod-backup-a0cd33}"
AWSCLI_IMAGE="amazon/aws-cli:2.42.4"
TEST_NS=opsflow-restore-test

# SQL in the MySQL pod of a namespace, as root; the password comes from the pod's own environment
sql() { # namespace pod query
  kubectl -n "$1" exec "$2" -c mysql -- bash -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot -t opsflow -e "$0"' "$3"
}
mysql_pod() { if [ "$1" = "$TEST_NS" ]; then echo restore-mysql; else echo opsflow-mysql-0; fi; }

s3_ls() { # objects in s3://BUCKET/mysql/, oldest first (listed by a short-lived pod with the instance role)
  kubectl -n opsflow-prod run "s3-list-$(date +%s)" --rm -i --quiet --restart=Never --image="$AWSCLI_IMAGE" \
    --env=AWS_REGION=us-east-1 --command -- aws s3 ls "s3://$BUCKET/mysql/" | grep '\.sql\.gz' | sort
}

case "${1:-}" in
  now)
    J="opsflow-mysql-backup-manual-$(date +%H%M%S)"
    kubectl -n opsflow-prod create job "$J" --from=cronjob/opsflow-mysql-backup
    kubectl -n opsflow-prod wait --for=condition=complete "job/$J" --timeout=300s
    kubectl -n opsflow-prod logs "job/$J" -c dump
    kubectl -n opsflow-prod logs "job/$J" -c upload
    echo "BACKUP DONE $(date -u +%FT%TZ)"
    ;;
  list)
    s3_ls
    ;;
  target-up)
    kubectl create namespace "$TEST_NS" --dry-run=client -o yaml | kubectl apply -f -
    kubectl label namespace "$TEST_NS" team=antares env=restore-test --overwrite >/dev/null
    kubectl -n "$TEST_NS" get secret opsflow-mysql-root >/dev/null 2>&1 || \
      kubectl -n "$TEST_NS" create secret generic opsflow-mysql-root \
        --from-literal=MYSQL_ROOT_PASSWORD="$(openssl rand -base64 24 | tr -d '=+/')"
    kubectl apply -f - <<YAML
apiVersion: v1
kind: Pod
metadata: { name: restore-mysql, namespace: $TEST_NS, labels: { app: restore-mysql, team: antares, env: restore-test } }
spec:
  containers:
    - name: mysql
      image: mysql:8.4
      env:
        - { name: MYSQL_DATABASE, value: opsflow }
        - name: MYSQL_ROOT_PASSWORD
          valueFrom: { secretKeyRef: { name: opsflow-mysql-root, key: MYSQL_ROOT_PASSWORD } }
      readinessProbe:
        exec: { command: ["bash", "-c", "MYSQL_PWD=\"\$MYSQL_ROOT_PASSWORD\" mysql -uroot -e 'SELECT 1'"] }
        periodSeconds: 5
      resources: { requests: { cpu: 100m, memory: 512Mi }, limits: { cpu: "1", memory: 1Gi } }
      volumeMounts: [ { name: data, mountPath: /var/lib/mysql } ]
  volumes: [ { name: data, emptyDir: {} } ]
---
apiVersion: v1
kind: Service
metadata: { name: opsflow-mysql, namespace: $TEST_NS, labels: { team: antares, env: restore-test } }
spec: { selector: { app: restore-mysql }, ports: [ { port: 3306 } ] }
YAML
    kubectl -n "$TEST_NS" wait --for=condition=Ready pod/restore-mysql --timeout=300s
    echo "TARGET READY $(date -u +%FT%TZ): empty MySQL in namespace $TEST_NS (emptyDir, deleted with the namespace)"
    ;;
  restore)
    NS="${2:?namespace}"; KEY="${3:?file name or latest}"
    if [ "$KEY" = latest ]; then KEY=$(s3_ls | tail -1 | awk '{print $4}'); fi
    [ -n "$KEY" ] || { echo "ERROR: no backup found in s3://$BUCKET/mysql/" >&2; exit 1; }
    echo "RESTORE START $(date -u +%FT%TZ): s3://$BUCKET/mysql/$KEY -> namespace $NS"
    kubectl -n "$NS" delete job opsflow-mysql-restore --ignore-not-found >/dev/null
    kubectl apply -f - <<YAML
apiVersion: batch/v1
kind: Job
metadata: { name: opsflow-mysql-restore, namespace: $NS, labels: { app: opsflow-mysql-restore, team: antares } }
spec:
  backoffLimit: 0
  activeDeadlineSeconds: 600
  template:
    spec:
      restartPolicy: Never
      volumes: [ { name: backup, emptyDir: {} } ]
      initContainers:
        - name: download
          image: $AWSCLI_IMAGE
          env: [ { name: AWS_REGION, value: us-east-1 } ]
          command: ["sh", "-c", "aws s3 cp s3://$BUCKET/mysql/$KEY /backup/restore.sql.gz --only-show-errors && ls -l /backup"]
          volumeMounts: [ { name: backup, mountPath: /backup } ]
      containers:
        - name: restore
          image: mysql:8.4
          env:
            - name: MYSQL_PWD
              valueFrom: { secretKeyRef: { name: opsflow-mysql-root, key: MYSQL_ROOT_PASSWORD } }
          command: ["bash", "-c", "set -o pipefail; gunzip -c /backup/restore.sql.gz | mysql -h opsflow-mysql -uroot opsflow && echo 'restore ok: $KEY'"]
          volumeMounts: [ { name: backup, mountPath: /backup } ]
YAML
    kubectl -n "$NS" wait --for=condition=complete job/opsflow-mysql-restore --timeout=300s
    kubectl -n "$NS" logs job/opsflow-mysql-restore -c restore
    echo "RESTORE DONE $(date -u +%FT%TZ): $KEY -> namespace $NS"
    ;;
  verify)
    NS="${2:?namespace}"; P=$(mysql_pod "$NS"); C="${3:-}"
    echo "== $NS row counts ($(date -u +%FT%TZ))"
    sql "$NS" "$P" "SELECT (SELECT COUNT(*) FROM products) AS products, (SELECT COUNT(*) FROM orders) AS orders, (SELECT COUNT(*) FROM order_items) AS order_items, (SELECT COUNT(*) FROM order_events) AS order_events, (SELECT MAX(id) FROM orders) AS max_order_id, (SELECT MAX(created_at) FROM orders) AS newest_order;"
    echo "== $NS newest 3 orders"
    sql "$NS" "$P" "SELECT id, order_code, customer_name, status, total_amount, created_at FROM orders ORDER BY id DESC LIMIT 3;"
    if [ -n "$C" ]; then
      C="${C//\'/}"   # no quotes in the name: it goes into SQL
      echo "== $NS orders of customer '$C'"
      sql "$NS" "$P" "SELECT id, order_code, customer_name, status, total_amount, created_at FROM orders WHERE customer_name = '$C';"
    fi
    ;;
  target-down)
    kubectl delete namespace "$TEST_NS" --ignore-not-found --wait=true
    echo "TARGET REMOVED $(date -u +%FT%TZ)"
    ;;
  *)
    sed -n '2,11p' "$0"; exit 1 ;;
esac
