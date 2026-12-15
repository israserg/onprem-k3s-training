# 07 Fleet: GitOps deploy of the demo app to the downstream cluster ds-1

Chain: **git push** -> ARC runner (k3s) builds -> **ghcr.io** stores the image -> **Fleet** (in Rancher) deploys the chart to `ds-1`.

```
app/        source of the image (nginx + memory game), copied from eks-demo-app
deploy/     the Helm chart + fleet.yaml (the thing Fleet deploys; the image tag is pinned in fleet.yaml)
gitrepo.yaml  tells Fleet: watch this repo path, deploy to the cluster named ds-1
```

## Steps (you push and apply)

1. Commit and push everything (`07-fleet-demo/` and `.github/workflows/build-push-ghcr.yml`).
   The push touches `07-fleet-demo/app/**`, so the workflow starts by itself (or run it from the Actions tab).
2. The ARC runner pod appears on the main cluster: `KUBECONFIG=~/.kube/k3s-training.yaml kubectl -n arc-runners get pods -w`.
3. The run summary shows the image tag, for example `1.0.3-ab12cd3`.
4. **Make the package public** (once): GitHub profile > Packages > `k3s-demo` > Package settings > Change visibility > Public.
   Otherwise ds-1 cannot pull it (it has no credentials).
5. Put the tag into `deploy/fleet.yaml` (`image.tag`), commit, push.
6. Check which labels Fleet put on the downstream cluster (selector in gitrepo.yaml relies on one of them):
   `kubectl --kubeconfig <rancher-local-kubeconfig> -n fleet-default get clusters.fleet.cattle.io --show-labels`
   (use the Rancher `local` context, i.e. your `KUBECONFIG=~/.kube/k3s-training.yaml`).
7. Apply the GitRepo on the Rancher cluster: `kubectl apply -f 07-fleet-demo/gitrepo.yaml`.
8. Watch: Rancher UI > Continuous Delivery (left menu) > Git Repos > `k3s-demo`, or
   `kubectl -n fleet-default get gitrepo,bundle,bundledeployment`.
9. On ds-1 (Rancher-downloaded kubeconfig, or `sudo /usr/local/bin/k3s kubectl` on the node):
   `kubectl -n demo get pods`, then `kubectl -n demo port-forward svc/demo 8080:80` and open http://localhost:8080.

## Exercises

- **Roll out a change:** edit `app/style.css`, push, wait for the build, change `image.tag` in fleet.yaml, push. Watch Fleet roll it.
- **Drift:** `kubectl -n demo scale deploy demo --replicas=5` on ds-1. Fleet reverts it. (Where is the desired state? In git.)
- **Rollback:** `git revert` the tag change.
- **Selectors:** change `targets` so it also matches `local`. What happens? (Rancher cluster gets the app too. That is why `local` should stay clean.)
- **Private package:** make the package private; the pod goes ImagePullBackOff. Fix it with an `imagePullSecret` (pull-only PAT with `read:packages`).

## Questions to be able to answer

- Push vs pull deployment: why does Fleet need no inbound access to ds-1? (Fleet agent on ds-1 pulls bundles, same outbound tunnel idea.)
- Fleet vs Argo CD: both pull-based GitOps; Fleet is built into Rancher and designed for many clusters (targets, selectors), Argo CD has a richer UI/ecosystem.
- Why pin the image tag in git instead of `latest`? (Reproducible, auditable, rollback = revert.)
