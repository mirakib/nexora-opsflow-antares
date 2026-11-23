#!/usr/bin/env bash
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive

# 1. Configure 2 GB swap file to prevent Linux OOM kills during Jenkins/Trivy runs
if [ ! -f /swapfile ]; then
  fallocate -l 2G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

# 2. Install base OS utilities
apt-get update -y
apt-get install -y curl ca-certificates gnupg jq apt-transport-https

# 3. Install single-node K3s (idempotent check)
if ! command -v k3s >/dev/null 2>&1; then
  curl -sfL https://get.k3s.io | INSTALL_K3S_EXEC="--write-kubeconfig-mode 644 --node-ip 192.168.56.50" sh -
fi

# 4. Configure kubectl access for the default vagrant user
mkdir -p /home/vagrant/.kube
cp /etc/rancher/k3s/k3s.yaml /home/vagrant/.kube/config
chown -R vagrant:vagrant /home/vagrant/.kube
grep -qxF 'export KUBECONFIG=/home/vagrant/.kube/config' /home/vagrant/.bashrc || \
  echo 'export KUBECONFIG=/home/vagrant/.kube/config' >> /home/vagrant/.bashrc

# 5. Block until K3s node reaches Ready state
until kubectl --kubeconfig=/etc/rancher/k3s/k3s.yaml get nodes | grep -q " Ready"; do
  echo "Waiting for K3s node to become Ready..."
  sleep 3
done

kubectl --kubeconfig=/etc/rancher/k3s/k3s.yaml get nodes