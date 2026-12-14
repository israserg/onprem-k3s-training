#!/usr/bin/env bash
# Installs Rancher on the k3s cluster with the "corporate" wildcard cert (own cert, so no cert-manager needed).
#   read -rs RANCHER_BOOTSTRAP_PASSWORD; export RANCHER_BOOTSTRAP_PASSWORD     (min 12 chars; first-login password)
#   bash ~/work/onprem-k3s-training/05-rancher/install.sh
set -euo pipefail
: "${RANCHER_BOOTSTRAP_PASSWORD:?set RANCHER_BOOTSTRAP_PASSWORD}"
export KUBECONFIG=${KUBECONFIG:-$HOME/.kube/k3s-training.yaml}
D=${CORP_CA_DIR:-$HOME/corp-ca-training}; HOST=rancher.k3s.corp.example.com
[ "$(kubectl config current-context)" = "k3s-training" ] || { echo "wrong kube context, aborting"; exit 1; }
[ -f "$D/wildcard.crt" ] || { echo "run make-corp-ca.sh first"; exit 1; }

kubectl create namespace cattle-system --dry-run=client -o yaml | kubectl apply -f -
# Ingress certificate (leaf + any intermediates) and the CA bundle Rancher hands to its agents
kubectl -n cattle-system create secret tls tls-rancher-ingress --cert="$D/wildcard.crt" --key="$D/wildcard.key" --dry-run=client -o yaml | kubectl apply -f -
kubectl -n cattle-system create secret generic tls-ca --from-file=cacerts.pem="$D/ca.crt" --dry-run=client -o yaml | kubectl apply -f -

helm repo add rancher-stable https://releases.rancher.com/server-charts/stable >/dev/null
helm repo update rancher-stable >/dev/null
helm upgrade --install rancher rancher-stable/rancher --version 2.16.0 -n cattle-system \
  --set hostname="$HOST" --set bootstrapPassword="$RANCHER_BOOTSTRAP_PASSWORD" \
  --set ingress.tls.source=secret --set privateCA=true --set replicas=1 --set ingress.ingressClassName=traefik

kubectl -n cattle-system rollout status deploy/rancher --timeout=600s
kubectl -n cattle-system get ingress
