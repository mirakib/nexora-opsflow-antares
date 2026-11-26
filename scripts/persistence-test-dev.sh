#!/usr/bin/env bash
# D2-03.4 - Persistence test: an order created in the UI survives deletion of the MySQL pod.
# Usage (in the VM, from /workspace), AFTER creating the order in the browser:
#   bash scripts/persistence-test-dev.sh "Persistence Test D2" | tee ~/evidence/d2-03.4.txt
# Passes when the MySQL pod UID changes (new pod) and the same order ID/code is still returned.
set -euo pipefail

NS="${NS:-opsflow-dev}"                       # PROD: NS=opsflow-prod
URL="${URL:-http://192.168.56.50:30080}"      # PROD: URL=http://127.0.0.1:30080 (run on the instance)

NAME="${1:?usage: persistence-test-dev.sh \"<customer name used in the UI>\"}"
Q=$(printf %s "$NAME" | jq -sRr @uri)

show() {
  echo "time        : $(date -Is)"
  echo "mysql pod   : $(kubectl -n "$NS" get pod opsflow-mysql-0 -o jsonpath='{.metadata.uid}')  (uid)"
  echo "pvc         : $(kubectl -n "$NS" get pvc data-opsflow-mysql-0 -o jsonpath='{.metadata.uid} {.status.phase}')"
  curl -fsS "$URL/api/orders?q=$Q" | jq -c '.orders[] | {id, orderCode, customerName, status, total}'
}

echo "=== BEFORE ==="
BEFORE=$(show); echo "$BEFORE"
grep -q '"id"' <<<"$BEFORE" || { echo "FAIL: no order found for \"$NAME\" - create it in the UI first" >&2; exit 1; }

echo; echo "=== DELETE MySQL pod $(date -Is) ==="
kubectl -n "$NS" delete pod opsflow-mysql-0
kubectl -n "$NS" wait --for=condition=Ready pod/opsflow-mysql-0 --timeout=300s
kubectl -n "$NS" rollout status deployment/opsflow-backend --timeout=120s
kubectl -n "$NS" get pods

echo; echo "=== AFTER ==="
AFTER=$(show); echo "$AFTER"

echo; echo "=== RESULT ==="
uid_b=$(sed -n 's/^mysql pod   : \([^ ]*\).*/\1/p' <<<"$BEFORE"); uid_a=$(sed -n 's/^mysql pod   : \([^ ]*\).*/\1/p' <<<"$AFTER")
ord_b=$(grep '"id"' <<<"$BEFORE"); ord_a=$(grep '"id"' <<<"$AFTER")
if [ "$uid_b" != "$uid_a" ] && [ "$ord_b" = "$ord_a" ]; then
  echo "PASS: new MySQL pod ($uid_b -> $uid_a), same order(s) before and after"
else
  echo "FAIL: pod uid before=$uid_b after=$uid_a; orders equal? $([ "$ord_b" = "$ord_a" ] && echo yes || echo no)"; exit 1
fi
