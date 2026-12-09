#!/usr/bin/env bash
# Installs ARC (controller + one runner scale set) on the k3s cluster.
# Needs: GITHUB_CONFIG_URL (repo or org URL) and GITHUB_TOKEN (PAT) in the environment. Never put the token in a file.
#   export GITHUB_CONFIG_URL=https://github.com/<owner>/<repo>
#   read -rs GITHUB_TOKEN; export GITHUB_TOKEN
#   bash ~/work/onprem-k3s-training/03-arc/install.sh
set -euo pipefail
: "${GITHUB_CONFIG_URL:?set GITHUB_CONFIG_URL}" "${GITHUB_TOKEN:?set GITHUB_TOKEN}"
export KUBECONFIG=${KUBECONFIG:-$HOME/.kube/k3s-training.yaml}
VER=0.15.1
REG=oci://ghcr.io/actions/actions-runner-controller-charts
HERE="$(cd "$(dirname "$0")" && pwd)"

echo "context: $(kubectl config current-context)"
[ "$(kubectl config current-context)" = "k3s-training" ] || { echo "wrong kube context, aborting"; exit 1; }

helm upgrade --install arc "$REG/gha-runner-scale-set-controller" --version "$VER" -n arc-systems --create-namespace --wait

kubectl create namespace arc-runners --dry-run=client -o yaml | kubectl apply -f -
kubectl -n arc-runners create secret generic arc-github-credentials --from-literal=github_token="$GITHUB_TOKEN" --dry-run=client -o yaml | kubectl apply -f -

helm upgrade --install k3s-runners "$REG/gha-runner-scale-set" --version "$VER" -n arc-runners \
  -f "$HERE/runner-values.yaml" --set githubConfigUrl="$GITHUB_CONFIG_URL" --set githubConfigSecret=arc-github-credentials --wait

kubectl get pods -n arc-systems
kubectl get autoscalingrunnersets -n arc-runners
