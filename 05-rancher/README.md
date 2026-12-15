# Phase 6: Rancher (management layer) with a "corporate" wildcard certificate

Goal: install Rancher on the k3s cluster, serve it with a wildcard cert from a private CA (simulating the corporate CA),
then practice what the job asks for: projects/RBAC, GitOps with Fleet, backup, and (optional) managing a second cluster.

> Rancher chart 2.16.0 is pinned (`kubeVersion < 1.38`, we run k3s 1.37). The chart installing is not the same as Rancher *supporting* that
> Kubernetes version: check the support matrix on suse.com for the current Rancher release before using a version like this in real life.

## Architecture
```
Browser (Windows) --HTTPS 443--> Traefik (k3s ingress) --> rancher (cattle-system)   cert: *.k3s.corp.example.com (private CA)
                                                            |
Downstream clusters: cattle-cluster-agent --outbound--> Rancher (needs to trust the private CA: that is what the `tls-ca` secret is for)
```
Own certificate (`ingress.tls.source=secret`) means **cert-manager is not required** (it is for Rancher-generated certs or Let's Encrypt).
We use `corp.example.com`, not `.local` (mDNS conflict), and `replicas=1` because this is a lab.

## 1. Resources: Rancher wants more memory than e2-medium (4 GB)
Resize all three VMs to `e2-standard-2` (2 vCPU / 8 GB, roughly $0.07/h each, so about $0.20/h for the cluster while running; check the current price).
`allow_stopping_for_update = true` is set in compute.tf, so Terraform stops, resizes and restarts the VMs itself. Also, the firewall rule now allows 80/443 from your IP only.
```bash
cd ~/work/onprem-k3s-training/01-terraform/infra && source ../../env.sh && echo 'machine_type = "e2-standard-2"' >> terraform.tfvars
terraform plan -out=tfplan
terraform apply tfplan
bash ~/work/onprem-k3s-training/scripts/cluster.sh start
```
Review the plan: expect 3 instances updated in place and 1 firewall rule updated. Old public IPs are lost on restart, which `cluster.sh start` handles.

## 2. The "corporate CA" and wildcard cert (kept in ~/corp-ca-training, outside the repo)
```bash
bash ~/work/onprem-k3s-training/05-rancher/make-corp-ca.sh
```
Check the output: issuer `Corp Training Root CA`, SANs `*.k3s.corp.example.com` and `k3s.corp.example.com`. Questions: why is only `ca.crt` safe to share?
Why does the wildcard not cover `a.b.k3s.corp.example.com`?

## 3. Install Rancher
```bash
export KUBECONFIG=~/.kube/k3s-training.yaml
read -rs RANCHER_BOOTSTRAP_PASSWORD; export RANCHER_BOOTSTRAP_PASSWORD
bash ~/work/onprem-k3s-training/05-rancher/install.sh
```
The script refuses to run unless the context is `k3s-training`. It creates the namespace, the TLS secret `tls-rancher-ingress`, the CA secret `tls-ca`, and installs the chart.
Watch: `kubectl -n cattle-system get pods -w` (rancher, rancher-webhook, later fleet in `cattle-fleet-system`).

## 4. Name resolution and trust (no corporate DNS here)
```bash
SERVER_IP=$(awk '/k3s-server-1/{f=1} f&&/ansible_host/{gsub(/"/,"",$2);print $2;exit}' ~/work/onprem-k3s-training/02-ansible/inventory.yml); echo "$SERVER_IP rancher.k3s.corp.example.com"
echo "$SERVER_IP rancher.k3s.corp.example.com" | sudo tee -a /etc/hosts
curl -sS --cacert ~/corp-ca-training/ca.crt https://rancher.k3s.corp.example.com/ping
curl -sS https://rancher.k3s.corp.example.com/ping
```
First curl: `pong` (the CA is trusted). Second: certificate error (CA unknown). That is exactly what happens on a node or runner that lacks the corporate CA.
For the browser (Windows): add the same line to `C:\Windows\System32\drivers\etc\hosts` (as administrator) and import `ca.crt`
(copy it with `cp ~/corp-ca-training/ca.crt /mnt/c/Users/<you>/Downloads/`) into "Trusted Root Certification Authorities", or click through the warning.
The IP changes on every VM start, so update both hosts files each time (no DNS = the on-prem reason DNS records matter).
Open https://rancher.k3s.corp.example.com, log in as `admin` with the bootstrap password, set the server URL, and look around.

## 5. Exercises
1. **Local cluster:** Cluster Management > `local` > Nodes/Workloads. Find the Rancher deployment, ARC and drill namespaces. Open the kubectl shell.
2. **Projects and RBAC:** create a Project `team-a` with a resource quota, move/create a namespace in it, create a local user `alice`, give her
   the Project Member role on `team-a` only. Log in as alice: she must see only that project. Compare with the cluster-admin kubeconfig.
3. **Fleet (GitOps):** Continuous Delivery > Git Repos > add `https://github.com/israserg/onprem-k3s-training` (path to a small manifest you add under `fleet/`),
   target the `local` cluster. Change the manifest in Git, watch Fleet reconcile. Compare with Argo CD from your EKS project.
4. **Backup:** install the `rancher-backup` chart from Apps, take a backup, and answer: what is lost if Rancher dies (management only), what is not (workloads)?
5. **Certificates:** replace the wildcard cert (re-run make-corp-ca.sh after deleting `~/corp-ca-training`, update the secret) and see what Rancher agents need (`tls-ca`).
6. **Optional, downstream cluster:** add a 4th VM `k3s-ds-1` (single-node k3s via Ansible group), then Import Existing in Rancher and run the registration
   command there. The new cluster must resolve and trust the Rancher URL (hostAliases on `cattle-cluster-agent` and the CA bundle). Not implemented yet; do it when needed.

## 6. Teardown
`helm uninstall rancher -n cattle-system` leaves CRDs and namespaces (cattle-*). Rancher's cleanup is its own documented procedure (system-tools / rancher-cleanup),
which is itself an interview point. For this lab it is easier to destroy the VMs or the project. Scale back to e2-medium by removing `machine_type` from terraform.tfvars.

## Interview questions
- What is Rancher, and what happens to workloads when the Rancher server is down?
- Rancher vs OpenShift vs plain kubectl+Argo CD? Rancher Fleet vs Argo CD?
- RKE2 vs k3s? How does Rancher provision each?
- How do you secure the Rancher UI with a corporate CA, and what must downstream clusters trust?
- How do you back up and restore Rancher? How do you upgrade it and then the downstream clusters (order)?
- How do Projects, global/cluster/project roles and an external identity provider (AD/SAML) fit together?

## Exercise 6: downstream cluster (import)

`k3s-ds-1` is a separate single-node k3s. Rancher (running on the `local` cluster) will manage it.

### Build it

```bash
cd ~/work/onprem-k3s-training/01-terraform/infra && terraform apply        # adds 1 VM, regenerates inventory.yml
cd ../../02-ansible && ansible downstream -m ping
ansible-playbook 00-prep.yml -e prep_hosts=downstream
ansible-playbook 06-downstream.yml
```

### Import it

1. Rancher UI > Cluster Management > **Import Existing** > **Generic**. Name it `ds-1`, then Create.
2. The page shows a `kubectl apply -f https://rancher.k3s.corp.example.com/v3/import/....yaml` command. Run it **on the downstream node**:
   `ssh rocky@<ds public ip>` then `sudo k3s kubectl apply -f https://...` (the node trusts the corporate CA and resolves the name via /etc/hosts).
3. Watch: `sudo k3s kubectl -n cattle-system get pods -w`. The `cattle-cluster-agent` starts and opens an OUTBOUND tunnel to Rancher.
4. The cluster turns Active in the UI. Note its provider is "Imported" (Rancher manages it but did not build it).

### Questions to answer

- Which direction are the connections? (ds -> Rancher only. Open a firewall for 443 on Rancher, nothing inbound on the downstream.)
- Why does a pod need CoreDNS config, when the node already has /etc/hosts? (Pods use CoreDNS, not the node hosts file.)
- Create a project and a user for `ds-1` and compare with `local`. Is `alice` allowed there? (No, bindings are per cluster.)
- `kubectl -n cattle-system get deploy` on ds-1: what did Rancher install? Remove the cluster in the UI and see what stays.
