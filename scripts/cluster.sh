#!/usr/bin/env bash
# Stop/start the whole k3s training cluster (3 GCP VMs) to save credits.
#   bash ~/work/onprem-k3s-training/scripts/cluster.sh stop|start|status
# start: boots VMs -> waits for SSH -> regenerates the Ansible inventory (public IPs change on every start)
#        -> re-runs site.yml (updates API cert SAN) -> refreshes ~/.kube/k3s-training.yaml.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/env.sh" >/dev/null
export PATH=$HOME/.local/bin:$PATH
export KUBECONFIG=$HOME/.kube/k3s-training.yaml
FILTER='name~^k3s-'

names() { gcloud compute instances list --project="$GCP_PROJECT_ID" --filter="$FILTER" --format='value(name)' | sort; }

status() {
  gcloud compute instances list --project="$GCP_PROJECT_ID" --filter="$FILTER" --format='table(name,zone.basename(),status,networkInterfaces[0].accessConfigs[0].natIP:label=PUBLIC_IP)'
  if timeout 8 kubectl get nodes -o wide 2>/dev/null; then :; else echo "(kubectl: cluster not reachable)"; fi
}

# Preflight for start: the firewall only admits my_ip_cidr (terraform.tfvars). A home/DHCP address that changed since the
# last session makes SSH and kubectl time out AFTER the VMs are already running (and billing). Check first.
check_my_ip() {
  local now cfg
  now=$(curl -fsS --max-time 5 https://api.ipify.org 2>/dev/null || true)   # external lookup; sends nothing but the request itself
  cfg=$(sed -n 's/^my_ip_cidr[[:space:]]*=[[:space:]]*"\([0-9.]*\)\/32".*/\1/p' "$ROOT/01-terraform/infra/terraform.tfvars")
  if [ -z "$now" ] || [ -z "$cfg" ]; then echo "WARNING: could not compare your IP (now='${now:-?}', tfvars='${cfg:-?}'); continuing."; return 0; fi
  if [ "$now" = "$cfg" ]; then echo "Your IP $now matches my_ip_cidr."; return 0; fi
  echo "Your current IP is $now but the firewall allows $cfg."
  echo "Fix: set my_ip_cidr = \"$now/32\" in 01-terraform/infra/terraform.tfvars, then run: cd $ROOT/01-terraform/infra && terraform apply"
  echo "(Only the firewall rule k3s-allow-admin should change. Override this check with SKIP_IP_CHECK=1.)"
  [ "${SKIP_IP_CHECK:-0}" = 1 ] || exit 1
}

hosts_hint() {
  local ip
  ip=$(gcloud compute instances describe k3s-server-1 --project="$GCP_PROJECT_ID" --zone="$GCP_ZONE" --format='get(networkInterfaces[0].accessConfigs[0].natIP)')
  echo
  echo "Rancher hosts entry (WSL and Windows hosts file): $ip rancher.k3s.corp.example.com"
  echo "WSL: sudo sed -i '/rancher.k3s.corp.example.com/d' /etc/hosts && echo \"$ip rancher.k3s.corp.example.com\" | sudo tee -a /etc/hosts"
}

case "${1:-}" in
  status) status ;;
  stop)
    echo "Stopping: $(names | tr '\n' ' ')"
    # shellcheck disable=SC2046
    gcloud compute instances stop $(names) --project="$GCP_PROJECT_ID" --zone="$GCP_ZONE"
    echo "Stopped. Disks (and cluster state) are kept; only disk cost continues."
    ;;
  start)
    check_my_ip
    # shellcheck disable=SC2046
    gcloud compute instances start $(names) --project="$GCP_PROJECT_ID" --zone="$GCP_ZONE"

    echo "Refreshing Terraform state and regenerating the Ansible inventory (targeted, nothing else is changed)"
    ( cd "$ROOT/01-terraform/infra" && terraform apply -auto-approve -target=local_file.inventory )

    cd "$ROOT/02-ansible"
    echo "Waiting for SSH on all nodes"
    for i in $(seq 1 30); do ansible k3s_cluster -m ping >/dev/null 2>&1 && break; sleep 10; [ "$i" = 30 ] && { echo "SSH not ready, is your IP still in my_ip_cidr?"; exit 1; }; done

    ansible-playbook site.yml
    ansible-playbook fetch-kubeconfig.yml
    kubectl wait --for=condition=Ready node --all --timeout=300s
    status
    hosts_hint
    ;;
  *) echo "usage: $0 stop|start|status"; exit 1 ;;
esac
