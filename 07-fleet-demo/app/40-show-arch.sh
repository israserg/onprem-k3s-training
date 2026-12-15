#!/bin/sh
# Runs when the container starts: the nginx image executes every *.sh file in
# /docker-entrypoint.d/ before it starts nginx. It fills the placeholders in the page, so the
# page shows which CPU architecture, pod and node served it. This is what makes the multi-arch
# image visible in the demo.
#
# This file must be executable in git (mode 755): the nginx entrypoint skips scripts that are not.
set -e

case "$(uname -m)" in
  x86_64)  arch="amd64 (x86_64)" ;;
  aarch64) arch="arm64 (aarch64, AWS Graviton)" ;;
  *)       arch="$(uname -m)" ;;
esac

# HOSTNAME is the pod name inside Kubernetes. NODE_NAME is set by the Deployment (downward API).
sed -i \
  -e "s|__ARCH__|${arch}|g" \
  -e "s|__POD__|${HOSTNAME:-unknown}|g" \
  -e "s|__NODE__|${NODE_NAME:-unknown}|g" \
  /usr/share/nginx/html/index.html

echo "40-show-arch.sh: serving as ${arch}"
