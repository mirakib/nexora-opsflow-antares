#!/usr/bin/env bash
# D4-04 (#657511) - Provisions the team monitoring VM: Docker + Compose, Prometheus config from the targets
# in monitoring/.env (not in Git), a generated Grafana admin password, then starts the stack.
# Idempotent: safe to re-run with `vagrant provision`.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
DIR=/monitoring

# 1. Docker Engine + Compose plugin (official Docker repository)
if ! command -v docker >/dev/null 2>&1; then
  apt-get update -y
  apt-get install -y ca-certificates curl gnupg
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
    > /etc/apt/sources.list.d/docker.list
  apt-get update -y
  apt-get install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin
fi
systemctl enable --now docker
usermod -aG docker vagrant

# 2. Scrape targets from monitoring/.env (DEV_HOST = Sujoy's office-LAN IP, PROD_HOST = PROD Elastic IP)
if [ ! -f "$DIR/.env" ]; then
  echo "ERROR: create monitoring/.env from monitoring/.env.example first" >&2; exit 1
fi
DEV_HOST=$(tr -d '\r' < "$DIR/.env" | sed -n 's/^DEV_HOST=//p')
PROD_HOST=$(tr -d '\r' < "$DIR/.env" | sed -n 's/^PROD_HOST=//p')
[ -n "$DEV_HOST" ] && [ -n "$PROD_HOST" ] || { echo "ERROR: DEV_HOST and PROD_HOST must be set in monitoring/.env" >&2; exit 1; }
sed -e "s|__DEV_HOST__|${DEV_HOST}|g" -e "s|__PROD_HOST__|${PROD_HOST}|g" \
  "$DIR/prometheus.yml.tpl" > "$DIR/prometheus.yml"

# 3. Grafana admin password: generated once, kept only on this workstation (never in Git)
[ -f "$DIR/.env.grafana" ] || echo "GF_SECURITY_ADMIN_PASSWORD=$(openssl rand -base64 18 | tr -d '=+/')" > "$DIR/.env.grafana"

# 4. Start (or update) Prometheus and Grafana
docker compose -f "$DIR/docker-compose.yml" --project-directory "$DIR" up -d
docker compose -f "$DIR/docker-compose.yml" --project-directory "$DIR" restart prometheus grafana   # reload targets, rules, dashboards
docker compose -f "$DIR/docker-compose.yml" --project-directory "$DIR" ps
echo "Prometheus: http://192.168.56.60:9090   Grafana: http://192.168.56.60:3000 (admin password in monitoring/.env.grafana)"
