# Phase 4: ARC runners (GitHub Actions on k3s)

## Architecture
```
GitHub  <---outbound HTTPS long-poll---  listener pod (arc-systems)
                                         controller (arc-systems)  --creates-->  ephemeral runner pods (arc-runners)
```
Nothing inbound: the cluster only needs outbound HTTPS to GitHub, which is why this works behind a corporate firewall
or NAT on-prem. Scale-to-zero: with `minRunners: 0` a runner pod appears per queued job and is deleted afterwards.
Differences from your EKS setup: no Karpenter (fixed nodes, so `maxRunners` is bounded by node capacity), no IRSA/Pod Identity
(a pod that needs cloud access would use a stored secret or OIDC), local-path instead of EBS.

## Prerequisites (you)
1. A GitHub repo for the runners (e.g. a new `onprem-k3s-training` repo, or an existing one).
2. A PAT. Classic with `repo` scope (as on EKS), or fine-grained with repository "Administration: read/write" on that repo. Training only;
   a **GitHub App** (`github_app_id`, `github_app_installation_id`, `github_app_private_key` in the secret) is the production choice: short-lived tokens, no personal account.

## Install
```bash
export GITHUB_CONFIG_URL=https://github.com/<owner>/<repo>
read -rs GITHUB_TOKEN; export GITHUB_TOKEN
bash ~/work/onprem-k3s-training/03-arc/install.sh
```
The script refuses to run unless the kube context is `k3s-training`. Expected: controller pod + a listener pod `k3s-runners-...-listener`
in `arc-systems`, no runner pods yet (min 0). In the repo: Settings > Actions > Runners shows `k3s-runners`.

## Test
The workflow is [.github/workflows/arc-smoke-test.yml](../.github/workflows/arc-smoke-test.yml) (repo root). Push the workspace, then run it from the Actions tab.
Watch it: `KUBECONFIG=~/.kube/k3s-training.yaml kubectl get pods -n arc-runners -w` (or k9s).

## Debug
```bash
kubectl get pods -A | grep arc
kubectl logs -n arc-systems deploy/arc-gha-rs-controller
kubectl logs -n arc-systems -l actions.github.com/scale-set-name=k3s-runners
kubectl get ephemeralrunners,ephemeralrunnersets,autoscalingrunnersets -A
```
No listener pod: usually a bad token or URL (see the controller log). Job stays queued: label mismatch (`runs-on` must equal the release name).

## Cleanup / teardown order
`helm uninstall k3s-runners -n arc-runners` first, then `helm uninstall arc -n arc-systems` (the controller deregisters the scale set with GitHub).

## Interview questions
- ARC legacy (summerwind, webhooks/PAT, RunnerDeployment) vs the current runner scale set model (listener + long poll)?
- Why ephemeral runners? Why is dind privileged, and what are the alternatives (kubernetes container mode, Kaniko/buildah)?
- How do runners authenticate to GitHub (PAT vs GitHub App), and to the cloud (OIDC vs stored keys)?
- Scaling: min/max runners, node capacity, resource requests, one scale set per team/repo.
- What if the controller is down? Running jobs continue; new jobs are not picked up.
