#!/usr/bin/env bash
# D3-02.2 - Verifies an OpsFlow deployment after the pipeline deployed it. Any failed check exits non-zero,
# which fails the Jenkins stage (Handbook 8.2 D3-02).
#   bash scripts/verify-env.sh <namespace> <base-url> <expected-backend-image> <expected-frontend-image>
#   e.g. bash scripts/verify-env.sh opsflow-dev http://192.168.56.50:30080 \
#          <acct>.dkr.ecr.us-east-1.amazonaws.com/opsflow-antares-backend@sha256:... \
#          <acct>.dkr.ecr.us-east-1.amazonaws.com/opsflow-antares-frontend@sha256:...
# Checks: 1 rollout complete, 2 every pod Ready, 3 pods run exactly the expected image,
#         4 health endpoint reports the database connected, 5 functional smoke test, 6 /metrics not exposed.
set -euo pipefail
NS="${1:?namespace}"; URL="${2:?base url}"; BE_IMAGE="${3:?backend image}"; FE_IMAGE="${4:?frontend image}"
TIMEOUT="${ROLLOUT_TIMEOUT:-300s}"

fail() { echo "VERIFY FAILED: $*" >&2; exit 1; }
ok()   { echo "  OK  $*"; }

# GET with retries; prints the body, fails if the status is not the expected one
http_get() { # url expected_status
  local body code
  for _ in 1 2 3 4 5 6; do
    body=$(curl -s -m 10 -w '\n%{http_code}' "$1" || true)
    code="${body##*$'\n'}"; body="${body%$'\n'*}"
    [ "$code" = "$2" ] && { printf '%s' "$body"; return 0; }
    sleep 5
  done
  echo "GET $1 returned HTTP ${code:-none}, expected $2" >&2
  return 1
}

echo "== 1. Rollout"
for d in opsflow-backend opsflow-frontend; do
  kubectl -n "$NS" rollout status "deployment/$d" --timeout="$TIMEOUT" >/dev/null || fail "rollout of $d did not complete"
  ok "deployment/$d rolled out"
done

echo "== 2. Readiness"
for app in opsflow-mysql opsflow-backend opsflow-frontend; do
  kubectl -n "$NS" wait --for=condition=Ready pod -l "app=$app" --timeout=120s >/dev/null || fail "pods of $app not Ready"
  ok "all $app pods Ready ($(kubectl -n "$NS" get pods -l "app=$app" --no-headers | wc -l))"
done

echo "== 3. Running image = image just built"
check_image() { # deployment expected
  local spec ids digest
  spec=$(kubectl -n "$NS" get "deployment/$1" -o jsonpath='{.spec.template.spec.containers[0].image}')
  [ "$spec" = "$2" ] || fail "$1 spec image is $spec, expected $2"
  digest="${2##*@}"
  if [ "$digest" != "$2" ]; then   # expected image is pinned by digest: every pod must run that digest
    ids=$(kubectl -n "$NS" get pods -l "app=$1" -o jsonpath='{range .items[*]}{.status.containerStatuses[0].imageID}{"\n"}{end}')
    while read -r id; do
      [ -z "$id" ] && continue
      [ "${id##*@}" = "$digest" ] || fail "a $1 pod runs $id, expected digest $digest"
    done <<< "$ids"
  fi
  ok "$1 runs $2"
}
check_image opsflow-backend "$BE_IMAGE"
check_image opsflow-frontend "$FE_IMAGE"

echo "== 4. Health endpoint"
ready=$(http_get "$URL/health/ready" 200) || fail "/health/ready not 200"
echo "$ready" | grep -q '"database":"connected"' || fail "/health/ready does not report the database connected: $ready"
ok "/health/ready -> $ready"

echo "== 5. Functional smoke test"
http_get "$URL/" 200 | grep -qi '<div id="root"' || fail "frontend page does not contain the app root"
ok "frontend page served"
products=$(http_get "$URL/api/products?limit=5" 200) || fail "/api/products not 200"
count=$(echo "$products" | jq -r '.count // 0')
[ "$count" -gt 0 ] || fail "/api/products returned no products: $products"
ok "/api/products returned $count products through the frontend proxy"

echo "== 6. Metrics not exposed at the entry point (Handbook 5.3)"
http_get "$URL/metrics" 404 >/dev/null || fail "/metrics is reachable through the entry point"
ok "/metrics -> 404"

echo "VERIFY PASSED: $NS at $URL"
