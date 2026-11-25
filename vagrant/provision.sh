#!/usr/bin/env bash
# DEV VM provisioning for Nexora OpsFlow (Team Antares).
# Handbook 3.2: `vagrant destroy` + `vagrant up` must rebuild DEV with no manual steps.
# Idempotent: every step checks before it changes anything, so `vagrant provision` is safe to re-run.
set -euo pipefail
 
export DEBIAN_FRONTEND=noninteractive
NODE_IP="192.168.56.50"
REPO=/workspace          # repository root (synced folder from the Vagrantfile)
 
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
apt-get install -y curl ca-certificates gnupg jq apt-transport-https openssl unzip
 
# 3. Install single-node K3s (idempotent check)
if ! command -v k3s >/dev/null 2>&1; then
  curl -sfL https://get.k3s.io | INSTALL_K3S_EXEC="--write-kubeconfig-mode 644 --node-ip ${NODE_IP}" sh -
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
 
# 6. Docker Engine: image builder for D2-01 and the Jenkins Build stage (D2-04.3)
#    K3s keeps its own containerd; Docker brings a separate one. They do not conflict.
if ! command -v docker >/dev/null 2>&1; then
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
> /etc/apt/sources.list.d/docker.list
  apt-get update -y
  apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin
fi
systemctl enable --now docker
usermod -aG docker vagrant

# 6a. Docker Compose plugin (monitoring platform, D4-04) and tools for the pipeline / Terraform (D3)
apt-get install -y docker-compose-plugin
if ! command -v aws >/dev/null 2>&1; then                       # AWS CLI v2 (ECR push, D3-05)
  curl -fsSL https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip -o /tmp/awscliv2.zip
  unzip -q -o /tmp/awscliv2.zip -d /tmp && /tmp/aws/install && rm -rf /tmp/aws /tmp/awscliv2.zip
fi
if ! command -v terraform >/dev/null 2>&1; then                 # Terraform (D3-03)
  curl -fsSL https://apt.releases.hashicorp.com/gpg | gpg --dearmor -o /usr/share/keyrings/hashicorp.gpg
  echo "deb [signed-by=/usr/share/keyrings/hashicorp.gpg] https://apt.releases.hashicorp.com $(. /etc/os-release && echo "$VERSION_CODENAME") main" \
> /etc/apt/sources.list.d/hashicorp.list
  apt-get update -y && apt-get install -y terraform
fi
 
# 7. Jenkins LTS in the DEV VM (Handbook 3.2, 3.4; WBS D2-04.1)
#    Check the current signing-key file name on the official Jenkins Debian install page before merging.
apt-get install -y fontconfig openjdk-21-jre-headless
if [ ! -f /etc/apt/sources.list.d/jenkins.list ]; then
  curl -fsSL https://pkg.jenkins.io/debian-stable/jenkins.io-2026.key -o /usr/share/keyrings/jenkins-keyring.asc
  echo "deb [signed-by=/usr/share/keyrings/jenkins-keyring.asc] https://pkg.jenkins.io/debian-stable binary/" \
> /etc/apt/sources.list.d/jenkins.list
  apt-get update -y
fi
apt-get install -y jenkins
usermod -aG docker jenkins     # Build stage runs `docker build`. Known risk: docker group = root-equivalent.
 
# 7a. GitHub host key for SSH checkout with the read-only deploy key (D2-04.2)
install -d -o jenkins -g jenkins -m 700 /var/lib/jenkins/.ssh
if [ ! -s /var/lib/jenkins/.ssh/known_hosts ]; then
  ssh-keyscan -t ed25519 github.com > /var/lib/jenkins/.ssh/known_hosts   # verify against GitHub's published fingerprint
  chown jenkins:jenkins /var/lib/jenkins/.ssh/known_hosts
fi
 
# 7b. Admin password: generated once, kept only inside the VM, never in Git
install -d -m 700 /etc/jenkins
[ -f /etc/jenkins/admin.env ] || echo "JENKINS_ADMIN_PASSWORD=$(openssl rand -base64 24)" > /etc/jenkins/admin.env
chmod 600 /etc/jenkins/admin.env
 
# 7c. Plugins from jenkins/plugins.txt (pin name:version after the first install)
if [ -f "${REPO}/jenkins/plugins.txt" ]; then
  PM=/opt/jenkins-plugin-manager.jar
  [ -f "$PM" ] || curl -fsSL -o "$PM" \
https://github.com/jenkinsci/plugin-installation-manager-tool/releases/download/2.16.0/jenkins-plugin-manager-2.16.0.jar
  java -jar "$PM" --war /usr/share/java/jenkins.war \
    --plugin-download-directory /var/lib/jenkins/plugins \
    --plugin-file "${REPO}/jenkins/plugins.txt"
  chown -R jenkins:jenkins /var/lib/jenkins/plugins
fi
 
# 7d. Configuration as code (admin user, security, pipeline job). Without casc.yaml,
#     the setup wizard stays on so nobody is locked out.
if [ -f "${REPO}/jenkins/casc.yaml" ]; then
  install -o jenkins -g jenkins -m 640 "${REPO}/jenkins/casc.yaml" /var/lib/jenkins/casc.yaml
  install -d /etc/systemd/system/jenkins.service.d
  cat > /etc/systemd/system/jenkins.service.d/override.conf <<'CONF'
[Service]
Environment="JAVA_OPTS=-Djava.awt.headless=true -Djenkins.install.runSetupWizard=false"
Environment="CASC_JENKINS_CONFIG=/var/lib/jenkins/casc.yaml"
EnvironmentFile=/etc/jenkins/admin.env
CONF
else
  echo "WARNING: ${REPO}/jenkins/casc.yaml not found - Jenkins starts with the setup wizard."
fi
# 7e. Jenkins deploys to DEV (D3-02): kubeconfig readable only by the jenkins user
install -d -o jenkins -g jenkins -m 700 /var/lib/jenkins/.kube
install -o jenkins -g jenkins -m 600 /etc/rancher/k3s/k3s.yaml /var/lib/jenkins/.kube/config

# Restart so the docker group membership and any new config take effect
systemctl daemon-reload
systemctl enable jenkins
systemctl restart jenkins
 
# 8. Wait for Jenkins (up to 5 minutes), then print a summary
for _ in $(seq 1 60); do
  code=$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8080/login || true)
  [ "$code" = "200" ] && break
  sleep 5
done
echo "Docker : $(docker --version)"
echo "Jenkins: http://${NODE_IP}:8080 (HTTP ${code:-none}); admin password: sudo cat /etc/jenkins/admin.env"