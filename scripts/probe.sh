#!/usr/bin/env bash
# D5 (#657666, #658154, #657661, #658171, #658172, #658173) - Availability probe for live tests.
# One HTTP request every INTERVAL seconds; prints and saves: time, HTTP code, seconds, version (if any).
# Stops after MAX seconds or with Ctrl+C; both print a SUMMARY line (ok / failed / first and last failure).
#   bash scripts/probe.sh <url> <logfile> [interval_s=0.5] [max_s=3600]
#   e.g. bash scripts/probe.sh http://23.20.55.236:30080/api/version .evidence/d5-02-release-probe.txt
URL="${1:?usage: probe.sh <url> <logfile> [interval_s] [max_s]}"
OUT="${2:?logfile}"; IV="${3:-0.5}"; MAX="${4:-3600}"
ok=0; fail=0; first=""; last=""; start=$(date +%s); tmp=$(mktemp)
summary() {
  local line="SUMMARY $(date +%H:%M:%S) url=$URL ok=$ok failed=$fail first_failure=${first:--} last_failure=${last:--}"
  echo "$line"; echo "$line" >> "$OUT"; rm -f "$tmp"; exit 0
}
trap summary INT TERM
echo "START $(date '+%F %H:%M:%S') url=$URL interval=${IV}s" | tee -a "$OUT"
while [ $(( $(date +%s) - start )) -lt "$MAX" ]; do
  t=$(date +%H:%M:%S.%3N); : > "$tmp"
  r=$(curl -s -m 3 -o "$tmp" -w '%{http_code} %{time_total}' "$URL" 2>/dev/null); [ -n "$r" ] || r="000 -"
  code="${r%% *}"
  ver=$(grep -o '"version":"[^"]*"' "$tmp" 2>/dev/null | head -1 | cut -d'"' -f4)
  if [ "$code" = "200" ]; then ok=$((ok + 1)); else fail=$((fail + 1)); [ -z "$first" ] && first="$t"; last="$t"; fi
  line="$t $r ${ver:--}"
  echo "$line"; echo "$line" >> "$OUT"
  sleep "$IV"
done
summary
