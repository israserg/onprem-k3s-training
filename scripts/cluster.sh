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

case "${1:-}" in
  status) status ;;
  stop)
    echo "Stopping: $(names | tr '\n' ' ')"
    # shellcheck disable=SC2046
    gcloud compute instances stop $(names) --project="$GCP_PROJECT_ID" --zone="$GCP_ZONE"
    echo "Stopped. Disks (and cluster state) are kept; only disk cost continues."
    ;;
  start)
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
    ;;
  *) echo "usage: $0 stop|start|status"; exit 1 ;;
esac
