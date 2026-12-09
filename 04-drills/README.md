# Phase 5: Ops drills

Use `export KUBECONFIG=~/.kube/k3s-training.yaml`. Run `kubectl get ...` in one terminal, k9s or `-w` watchers in others.
Never paste real tokens into chats or commits. `$SERVER_IP` = server public IP (`bash scripts/cluster.sh status`).

---
## Exercise 1: kill a node and watch the rescheduling

### What you should be able to explain afterwards
Node dies -> kubelet stops posting heartbeats (Lease in kube-node-lease) -> after the grace period (about 40-60 s) the node controller marks it
`NotReady` and adds taints `node.kubernetes.io/not-ready` / `unreachable` (`NoExecute`) -> pods are evicted after their `tolerationSeconds`
(**300 s by default**, added automatically) -> the ReplicaSet creates replacements on healthy nodes. A StatefulSet does NOT do this blindly.

### Setup
```bash
kubectl apply -f ~/work/onprem-k3s-training/04-drills/ex1-rescheduling.yaml
kubectl -n drill get pods -o wide
```
Expect web-default 2 per node, web-fast 1 per node (spread constraint), `db-0` on some node with a PVC. Note which node holds `db-0`
and `kubectl -n drill exec db-0 -- cat /data/log.txt`.

### Part A: kill the agent that runs db-0
**Check first, because the scheduler places `db-0` on any node.** If you stop a different node, the StatefulSet lesson does not happen.
```bash
kubectl -n drill get pod db-0 -o wide
NODE=$(kubectl -n drill get pod db-0 -o jsonpath='{.spec.nodeName}'); echo "victim: $NODE"
```
It must be an agent (`k3s-agent-1` or `k3s-agent-2`). If `db-0` landed on `k3s-server-1`, run `kubectl delete ns drill` and re-apply the manifest until it lands on an agent
(deleting only the pod does not help: the local-path PVC pins it to the same node). Never stop the server in Part A (see Part C).

Start the watchers first. Terminal 1: `kubectl get nodes -w`. Terminal 2: `kubectl -n drill get pods -o wide -w`. Terminal 3: `kubectl get events -A -w`.
```bash
gcloud compute instances stop $NODE --zone europe-west1-b
```
Write down the timestamps:
| Event | Expected | Yours |
|---|---|---|
| node `NotReady` | ~40-60 s |  |
| web-fast pods replaced | ~20 s after NotReady |  |
| web-default pods replaced | ~300 s after NotReady |  |
| `db-0` | stays `Terminating`/`Unknown`, NOT rescheduled |  |

The node itself stays `NotReady` and is **not** removed: only a cloud controller, autoscaler or Karpenter deletes Node objects, and k3s on plain VMs has none of them.

Why db-0 stays: the StatefulSet guarantees at most one pod with that identity, and the API cannot know the node is really dead (it might only be
partitioned and still running the pod). Also the local-path PV has node affinity, so it cannot move anyway. Inspect:
`kubectl describe pv | grep -A3 "Node Affinity"`, `kubectl -n drill describe pod db-0`.

Recover (pick one, and note what happens to the data):
```bash
bash ~/work/onprem-k3s-training/scripts/cluster.sh start       # node returns, db-0 comes back on the same disk
kubectl -n drill exec db-0 -- cat /data/log.txt                # earlier line is still there, a new one appended
```
Alternative (data lost, simulates "the node is gone for good"): `kubectl delete node $NODE` and `kubectl -n drill delete pod db-0 --force`,
then the PVC stays pinned to the dead node, so delete the PVC too. This is why on-prem stateful workloads want replicated storage (Longhorn, Ceph).

### Part B: graceful comparison
```bash
kubectl drain k3s-agent-1 --ignore-daemonsets --delete-emptydir-data
kubectl -n drill get pods -o wide
kubectl uncordon k3s-agent-1
```
Pods move immediately (eviction API respects PodDisruptionBudgets). Questions: drain vs cordon vs delete node? What does a PDB do here?
Does `uncordon` rebalance the pods? (No: the scheduler only places new pods.)

### Part C: kill the server (single server, SQLite)
```bash
gcloud compute instances stop k3s-server-1 --zone europe-west1-b
kubectl get nodes          # fails: API down
```
The running pods on agents keep serving (nginx still answers); nothing can be changed or rescheduled, and an agent that restarts cannot rejoin.
Start it again with `scripts/cluster.sh start`. This is the argument for 3 servers with embedded etcd (next phase).

### Cleanup: `kubectl delete ns drill`

---
## Exercise 2: rotate the token and the certificates

### Background
- **Certs:** k3s creates its own CAs (10 years) and leaf certs (1 year, renewed automatically on k3s start when less than 90 days remain).
  `k3s certificate rotate` re-issues the leaf certs on demand, `rotate-ca` replaces the CAs (advanced, needs a custom CA bundle).
  Rotating leaves is NOT revocation: old client certs signed by the same CA stay valid until they expire.
- **Token:** `K10<sha256 of server CA>::server:<secret>`. The first part lets an agent verify the server's CA, the secret authenticates it.
  File: `/var/lib/rancher/k3s/server/token` (also `node-token`, the same here); `agent-token` can be a separate, weaker secret for agents only.

### Part A: certificates
1. Baseline (and keep the old kubeconfig to prove the "not revoked" point):
```bash
cp ~/.kube/k3s-training.yaml ~/.kube/k3s-training.before.yaml
echo | openssl s_client -connect $SERVER_IP:6443 2>/dev/null | openssl x509 -noout -serial -enddate
ssh rocky@$SERVER_IP 'sudo k3s certificate check --output table | head -12'
```
2. Rotate on the server (brief API outage; workloads on agents keep running):
```bash
ssh rocky@$SERVER_IP 'sudo systemctl stop k3s && sudo k3s certificate rotate && sudo systemctl start k3s'
```
3. Compare: the serial and dates of the serving cert from step 1 must change. Expiry is again about 1 year out.
```bash
echo | openssl s_client -connect $SERVER_IP:6443 2>/dev/null | openssl x509 -noout -serial -enddate
KUBECONFIG=~/.kube/k3s-training.before.yaml kubectl get nodes     # old admin cert: still accepted (no revocation)
cd ~/work/onprem-k3s-training/02-ansible && export PATH=$HOME/.local/bin:$PATH && ansible-playbook fetch-kubeconfig.yml
kubectl get nodes                                                  # new admin cert
```
4. Agents: repeat on one agent (`sudo systemctl stop k3s-agent && sudo k3s certificate rotate && sudo systemctl start k3s-agent`) and check the node stays `Ready`.
5. Think about: how would you alert before expiry (`k3s certificate check`, node exporter, blackbox probe on 6443)?
   What happens on a node that was powered off for more than a year?

### Part B: token (VERIFIED on k3s v1.37.3, single server, SQLite)
A token is `K10<hash of server CA>::server:<secret>`. The first 12 characters (`K10...`) are the CA hash and do NOT change on rotation;
compare a hash of the secret part instead (helpers below). Run in this order (single-line commands):
```bash
cd ~/work/onprem-k3s-training/02-ansible && export KUBECONFIG=~/.kube/k3s-training.yaml && export PATH=$HOME/.local/bin:$PATH
SERVER_IP=$(awk '/k3s-server-1/{f=1} f&&/ansible_host/{gsub(/"/,"",$2);print $2;exit}' inventory.yml); A1=$(awk '/k3s-agent-1/{f=1} f&&/ansible_host/{gsub(/"/,"",$2);print $2;exit}' inventory.yml)
SSH="ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR"
srv_hash() { $SSH rocky@$SERVER_IP 'sudo awk -F"::server:" "{print \$2}" /var/lib/rancher/k3s/server/token | tr -d "\n" | sha256sum | cut -c1-12'; }
agt_hash() { $SSH rocky@$A1 'sudo grep K3S_TOKEN /etc/systemd/system/k3s-agent.service.env | sed "s/.*::server://" | tr -d "\047\042\n" | sha256sum | cut -c1-12'; }
```
2. Clean state: `ansible-playbook site.yml`, then `echo "server: $(srv_hash)  agent: $(agt_hash)"`. Equal (hash A).
3. Rotate: `$SSH rocky@$SERVER_IP 'NEW=$(openssl rand -hex 32); sudo k3s token rotate --new-token "$NEW" && sudo systemctl restart k3s'`.
   Result: server hash changes (B), agent hash stays A, nodes stay `Ready`.
4. Restart an agent that still has the old token: `$SSH rocky@$A1 'sudo systemctl restart k3s-agent'`. Result: **comes back normally**. An agent that is already registered
   uses its own credentials (node password and client certs in `/var/lib/rancher/k3s/agent`), not the token. The token matters at registration:
   a new node, or one that lost its credentials, still needs the current one.
5. Sync: `ansible-playbook site.yml` (the role reads the token from the first server and rewrites the agents' `k3s-agent.service.env`). Agent hash = B.
6. Bootstrap tokens: `sudo k3s token create --ttl 10m` (the output contains the secret: do not paste it), `sudo k3s token list`, `sudo k3s token delete <id>`.
   They are Secrets `bootstrap-token-<id>` in `kube-system`, group `system:bootstrappers:k3s:default-node-token`, expire by TTL.
Not tested: a brand-new node joining with the OLD token (needs a spare VM, e.g. `agent_count = 3`).

---
## Questions to be ready for
- Default eviction time of a pod on a dead node, and how to tune it (tolerationSeconds, `--node-monitor-grace-period`)?
- Why does a StatefulSet not fail over automatically? What is a fencing mechanism?
- Drain vs cordon; PodDisruptionBudget; what happens on a node reboot with a PDB of minAvailable 1 and replicas 1?
- Certificate lifetimes in k3s vs kubeadm (`kubeadm certs renew`). Rotation vs revocation. How do you rotate a CA?
- Server token vs agent token vs bootstrap token. What does the hash in `K10...` do?
