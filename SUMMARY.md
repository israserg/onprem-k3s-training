# On-prem k3s training: summary and interview sheet

Lab: k3s on Rocky Linux 9 (RHEL-compatible) with GitHub ARC runners, simulated on GCP VMs. Rancher manages two clusters, Fleet deploys a demo app.

## What was built

```
Terraform ── VPC, firewall, 4 VMs, state in a GCS bucket
   │
   ├─ main cluster "k3s-training" (Rancher calls it "local"): k3s-server-1 + k3s-agent-1/2, e2-standard-2
   │     Ansible: OS prep (SELinux enforcing, firewalld ports, kernel modules, chrony) + k3s-io/k3s-ansible roles
   │     Helm:    Rancher 2.16 (own CA wildcard cert, built-in Fleet 0.17)  ·  ARC controller + scale set "k3s-runners" (min 0, max 2, dind)
   └─ downstream cluster "ds-1": k3s-ds-1 (e2-medium), standalone k3s, own playbook 06-downstream.yml,
         imported into Rancher (cattle-cluster-agent, outbound tunnel)

GitHub: push -> ARC runner (pod on the main cluster) builds + tests image -> ghcr.io/israserg/k3s-demo (public)
Git:    image tag pinned in 07-fleet-demo/deploy/fleet.yaml -> Fleet (on main) -> fleet-agent (on ds-1, outbound) -> app on ds-1
```

| Folder | Content |
|---|---|
| 01-terraform | bootstrap (state bucket), infra (network, `modules/k3s-vm`, inventory generation) |
| 02-ansible | prep playbook, k3s via k3s-ansible, kubeconfig fetch, `06-downstream.yml` |
| 03-arc | ARC install (controller + runner scale set) |
| 04-drills | node failure and rescheduling, certificate and token rotation |
| 05-rancher | install with corporate-style CA, Projects/RBAC, import of ds-1 |
| 07-fleet-demo | app, chart, `fleet.yaml` (tag pin), `gitrepo.yaml` |
| 08-terraform-drill | module + `moved`, `import`, drift (done via PR) |
| scripts/cluster.sh | stop / start / status of all VMs (cost control) |

## Commands to remember

```
bash scripts/cluster.sh start|stop|status       # start also refreshes inventory + kubeconfig; update the hosts entry for Rancher after start
export KUBECONFIG=~/.kube/k3s-training.yaml     # never the default kubeconfig (EKS/GKE contexts live there)
sudo /usr/local/bin/k3s kubectl ...             # on a node (sudo secure_path has no /usr/local/bin)
```

## Interview questions

### Kubernetes on-prem and k3s
1. **Why k3s on-prem?** One binary, low memory, bundles Traefik, CoreDNS, metrics-server, local-path storage, ServiceLB and Flannel. Fast to install and upgrade; good for edge and small clusters.
2. **Single server vs HA?** One server uses SQLite (kine). HA needs embedded etcd (`--cluster-init`) with an odd number of servers, minimum 3. Two servers are worse than one (no quorum if one fails). Agents have no quorum.
3. **How does an agent join?** With the server URL and token (`K10<CA hash>::server:<secret>`), via the server's private address. The first part is the CA hash and doesn't change on rotation.
4. **What breaks if a node dies?** Node goes NotReady, pods are evicted after 300 s (`tolerationSeconds`), Deployments reschedule, StatefulSet pods with local-path volumes do not fail over (data is on the dead node). The Node object is not deleted automatically on-prem.
5. **Why Rocky/RHEL specifics?** SELinux stays enforcing (k3s-selinux), firewalld stays on with explicit ports (10250/tcp, 8472/udp, 6443/tcp on servers, pod and service CIDRs trusted), `nm-cloud-setup` disabled, time sync.
6. **Which ports and what is unencrypted?** 6443 API, 10250 kubelet, 8472/udp Flannel VXLAN (unencrypted by default; WireGuard backend is an option), 2379-2380 etcd.

### Certificates and tokens
7. **Which certificates does k3s use?** Three CAs (server, client, request-header), valid 10 years, leaf certificates 1 year. `k3s certificate check|rotate|rotate-ca`.
8. **Does rotating certificates revoke the old kubeconfig?** No, an old admin kubeconfig keeps working. Revocation needs a CA rotation or a different auth method.
9. **What changes when the token is rotated?** Registered agents keep working (own node password and client certificate). The token matters at registration, so new nodes need the new one.
10. **Corporate CA scenario?** Let k3s keep its internal CAs. Prepare: ingress certificate (wildcard or per-service via cert-manager), corporate CA trusted on nodes, `registries.yaml` and ARC `githubServerTLS` for private CAs, proxy variables with `NO_PROXY` including 10.42.0.0/16 and 10.43.0.0/16, `--tls-san` for the API name, DNS, NTP. Avoid `.local` (mDNS). A wildcard covers one label and has a larger blast radius than per-service certificates.

### Rancher and Fleet
11. **What does Rancher do?** Multi-cluster management: one UI and API, central authentication and RBAC, provisioning (RKE2/k3s) or importing of existing clusters, built-in GitOps (Fleet).
12. **Why keep `local` clean?** It runs Rancher itself. Put workloads on downstream clusters, give users no access to `local`.
13. **How does a downstream connect?** The `cattle-cluster-agent` opens an outbound tunnel to Rancher, so the downstream needs no inbound access. kubectl through Rancher is proxied with impersonation of your Rancher user.
14. **Project vs namespace?** A Project groups namespaces inside one cluster and carries RBAC and a quota. Quota fields create a ResourceQuota per namespace; container defaults create a LimitRange.
15. **What are the Fleet resources?** `GitRepo` creates `Bundle`s (one per path with a chart), which become `BundleDeployment`s per target cluster; `fleet-agent` on the downstream applies them. Workspaces `fleet-local` (Rancher cluster) and `fleet-default` (downstream).
16. **Drift?** Fleet reports drift by default (`Modified`); it only reverts with `correctDrift.enabled: true`.
17. **Why pin the image tag in git?** Reproducible, auditable, rollback is `git revert`. The CI pipeline builds; it does not deploy.
18. **Fleet vs Argo CD?** Both are pull-based GitOps. Fleet is built into Rancher and made for many clusters (targets, selectors); Argo CD has the richer UI, history and diff.

### ARC and registries
19. **How do ARC runners work?** A controller plus a listener per scale set; runner pods are created on demand (min 0), run one job and disappear. Connectivity is outbound only. dind mode needs a privileged container.
20. **Authentication?** A personal access token here; a GitHub App for production (scoped, rotatable, not tied to a person).
21. **Why ghcr.io?** Integrates with GitHub identities and Actions (`GITHUB_TOKEN` can push). Public packages need no pull secret. Weaker than Artifactory in proxy/remote repositories and governance.
22. **ghcr push denied although login works?** The package already existed and was not linked to the repository: add the repository under Manage Actions access (Write).

### Terraform
23. **What does `terraform init` do?** Downloads providers into `.terraform/`, writes the lock file, configures the backend (and migrates state if it changed), downloads modules. It changes no infrastructure.
24. **What does `plan` do?** Loads all `.tf` files in the directory, builds a dependency graph from references (and `depends_on`), refreshes the state from the real resources, and prints the changes. `apply` executes the graph, up to 10 operations in parallel.
25. **Variables, locals, outputs, data sources?** Inputs (`variable`, set by tfvars, `TF_VAR_*`, `-var`), locals (computed values), outputs (exports), data sources (read-only lookups, e.g. the Rocky image).
26. **What is in the state and why a remote backend?** Mapping of code to real resource IDs, with attribute values including secrets. Remote backend (GCS here) gives sharing and locking.
27. **`count` vs `for_each`?** Removing an item from the middle of a `count` list shifts the indexes and replaces everything after it. `for_each` keys by name.
28. **How do you refactor without recreating resources?** `moved` blocks (or `terraform state mv`). Plan must say 0 to add/change/destroy. Keep the blocks until every state has applied them.
29. **How do you bring an existing resource under Terraform?** `import` block, `plan -generate-config-out` for a draft, tidy it (remove empty and default attributes), plan until `1 to import`, apply, remove the block.
30. **What happened in your refactor plan (5 to add, 5 to destroy)?** The image data source follows a family, a new image was published, so every VM wanted replacement. Fix: `lifecycle { ignore_changes = [boot_disk[0].initialize_params[0].image] }`. Trade-off: intended image changes are hidden; use `-replace`.
31. **State entry lost but resource exists?** Plan wants to create it, apply fails with "already exists". Fix: import it. Never create a new one under another name (orphan).

### Design discussion
32. **What would you add for production?** 3-server HA control plane, k3s upgrade process (system-upgrade-controller or Rancher), etcd snapshots and `rancher-backup`, GitHub App for ARC, per-service certificates (cert-manager), private registry with pull secrets, network policies, monitoring, an Ubuntu-capable prep playbook.
33. **kubeadm vs k3s vs RKE2?** kubeadm is upstream and manual; RKE2 is hardened (CIS, FIPS) for regulated environments; k3s is the lightest, aimed at edge and small clusters.

## Not covered (be honest in the interview)

HA control plane and etcd operations, k3s upgrades, backup and restore, GitHub App for ARC, private registry with pull secret, cert-manager, Ubuntu variant.

## Cleanup at the end of the whole project

- `cluster.sh stop` after every session (VMs cost money while running; disks always cost a little).
- Remove the test CA from the trust stores: WSL `sudo rm /usr/local/share/ca-certificates/corp-training-root-ca.crt && sudo update-ca-certificates --fresh`; Windows (admin PowerShell) `Get-ChildItem Cert:\LocalMachine\Root | Where-Object Subject -like "*Corp Training Root CA*" | Remove-Item`.
- Remove the `rancher.k3s.corp.example.com` entries from `/etc/hosts` (WSL) and the Windows hosts file.
- `terraform destroy` (or delete the GCP project) and delete the GCS state bucket.
- Delete the GitHub package `k3s-demo` and the personal access token used for ARC.
