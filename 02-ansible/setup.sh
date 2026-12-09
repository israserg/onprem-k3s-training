#!/usr/bin/env bash
# One-time: Ansible deps. Run: bash ~/work/onprem-k3s-training/02-ansible/setup.sh
set -euo pipefail
cd "$(dirname "$0")"
export PATH=$HOME/.local/bin:$PATH
command -v ansible >/dev/null || uv tool install --python 3.12 ansible-core --with netaddr
[ -d k3s-ansible ] || git clone --depth 1 https://github.com/k3s-io/k3s-ansible k3s-ansible
ansible-galaxy collection install -r requirements.yml
ansible --version | head -1
