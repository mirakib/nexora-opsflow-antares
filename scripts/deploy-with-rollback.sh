#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
case "${1:-}" in
  dev)  ns=opsflow-dev;  url=${DEV_URL:?} ;;
  prod) ns=opsflow-prod; url=${PROD_URL:?} ;;
  *) echo "Usage: deploy-with-rollback.sh dev|prod" >&2; exit 2 ;;
esac
env_name=$1
: "${BACKEND_IMAGE:?}" "${FRONTEND_IMAGE:?}"
umask 077
snap=$(mktemp -d)
trap 'rm -rf -- "$snap"' EXIT
k=(kubectl -n "$ns")
workloads=(opsflow-backend opsflow-frontend)
stamp() { date -u +%FT%TZ; }
verify() { bash scripts/verify-env.sh "$ns" "$url" "$1" "$2"; }

for name in "${workloads[@]}"; do
  "${k[@]}" get deployment "$name" --ignore-not-found -o json > "$snap/$name.json"
done
baseline=false
if [[ -s "$snap/opsflow-backend.json" || -s "$snap/opsflow-frontend.json" ]]; then
  for name in "${workloads[@]}"; do
    [[ -s "$snap/$name.json" ]] || { echo "Partial baseline: missing $name"; exit 1; }
    jq -e '.spec.template' "$snap/$name.json" >/dev/null
  done
  old_be=$(jq -er '.spec.template.spec.containers[0].image' "$snap/opsflow-backend.json")
  old_fe=$(jq -er '.spec.template.spec.containers[0].image' "$snap/opsflow-frontend.json")
  "${k[@]}" get configmap opsflow-backend-config -o json |
    jq -e '.data' > "$snap/config.json"
  verify "$old_be" "$old_fe"
  baseline=true
  echo "$(stamp) verified baseline $ns $old_be $old_fe"
else
  echo "$(stamp) first application deployment; no previous templates"
fi

echo "$(stamp) deploying $ns $BACKEND_IMAGE $FRONTEND_IMAGE"
if bash "k8s/deploy-$env_name.sh" && verify "$BACKEND_IMAGE" "$FRONTEND_IMAGE"; then
  exit 0
else
  failed_rc=$?
fi
echo "$(stamp) deployment or verification failed (exit $failed_rc)"
if [[ $baseline == false ]]; then exit "$failed_rc"; fi

# Restore the whole data map, including removal of keys added by the bad release.
# JSON Patch add replaces an existing member and also works if it was removed.
jq '[{op:"add",path:"/data",value:.}]' "$snap/config.json" > "$snap/config.patch"
"${k[@]}" patch configmap opsflow-backend-config --type=json --patch-file "$snap/config.patch"

for name in "${workloads[@]}"; do
  # Force replacement pods to read the restored config even for config-only failures.
  jq --arg run "${BUILD_TAG:-$(stamp)}" '
    .spec.template
    | .metadata.annotations["opsflow/recovery-run"] = $run
    | [{op:"replace",path:"/spec/template",value:.}]
  ' "$snap/$name.json" > "$snap/template.patch"
  "${k[@]}" patch deployment "$name" --type=json --patch-file "$snap/template.patch"
done
verify "$old_be" "$old_fe"
echo "$(stamp) AUTOMATIC ROLLBACK VERIFIED $ns $old_be $old_fe"
exit "$failed_rc"
