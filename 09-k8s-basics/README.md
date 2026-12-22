# 09 Kubernetes basics: interview prep (Sunday hands-on, Monday review)

Goal: be able to explain the core objects in plain words AND diagnose a broken workload quickly.
Everything runs on the lab cluster (main cluster, namespace `basics`). NOT YET RUN: the manifests were only syntax-checked,
because the cluster was stopped when they were written. If a drill behaves differently from what is written here, that is
worth understanding, not a reason to skip it.

## Start

```
bash ~/work/onprem-k3s-training/scripts/cluster.sh start
export KUBECONFIG=~/.kube/k3s-training.yaml
kubectl get nodes
kubectl create namespace basics
```

(The start script checks your laptop IP first. Rancher and ARC are also running on this cluster; leave them alone.)
Use `k9s` in a second terminal while you work: seeing pods change live is half of the learning.

## Plan for Sunday (about 4 hours; the order matters, each block builds on the previous)

| Time | Block | Do |
|---|---|---|
| 20 min | 0. Warm-up | Read "What happens on kubectl apply" below, say it out loud without looking |
| 40 min | 1. Deployments | Drill 1 |
| 30 min | 2. Probes | Drill 2 |
| 30 min | 3. Resources | Drill 3 and Drill 5 |
| 30 min | 4. Config and RBAC | Drill 6 and Drill 7 |
| 20 min | 5. Node maintenance | Drill 8 |
| 60 min | 6. Troubleshooting game | `broken/all.yaml` |
| 30 min | 7. Questions | `QUESTIONS.md`: cover the answer, say yours, compare |

Monday morning: only re-read the 60-second explanations and the questions you got wrong. Do not start new topics.

## What happens on `kubectl apply -f deploy.yaml` (say it in 60 seconds)

1. kubectl sends the object to the **API server**: authentication (who), authorization/RBAC (may they), admission (mutate/validate), then it is stored in **etcd** (in k3s: SQLite or embedded etcd).
2. The **Deployment controller** (in controller-manager) sees the new Deployment and creates a **ReplicaSet**; the ReplicaSet controller creates the **Pods** (just objects, no node yet).
3. The **scheduler** picks a node for each unscheduled Pod (filters by requests, taints, affinity; then scores) and writes the node name into the Pod.
4. The **kubelet** on that node sees a Pod assigned to it, asks the container runtime (containerd) to pull the image and start the containers, sets up networking through the **CNI** (Flannel here) and reports status back.
5. Probes decide Ready; the **Service/EndpointSlice** controller adds Ready pods to the Service; **kube-proxy** (in k3s, built in) programs the rules that make the Service IP reach them.

Everything is a controller comparing desired state (in etcd) with actual state, and acting. That is the one idea behind Kubernetes.

## Drills

Run from this directory. Use `-n basics` or set it: `kubectl config set-context --current --namespace=basics` (careful: this changes your kubeconfig context; undo with `--namespace=default`).

### Drill 1: Deployment, rolling update, rollback
```
kubectl apply -f manifests/d1-web.yaml
kubectl -n basics get deploy,rs,pods,svc,endpoints
kubectl -n basics set image deploy/web nginx=nginx:1.28-alpine
kubectl -n basics rollout status deploy/web
kubectl -n basics get rs                       # two ReplicaSets: old one scaled to 0 (kept for rollback)
kubectl -n basics set image deploy/web nginx=nginx:does-not-exist
kubectl -n basics rollout status deploy/web --timeout=30s
kubectl -n basics get pods                     # old pods still Running: maxUnavailable 0 protected you
kubectl -n basics rollout history deploy/web
kubectl -n basics rollout undo deploy/web
```
Questions to answer yourself: why did the site stay up during the bad update? Which object remembers the old version? What would change with `maxUnavailable: 1`?

Call the service from inside the cluster:
```
kubectl -n basics run tmp --rm -it --restart=Never --image=busybox:1.36 -- wget -qO- -T 3 http://web
```
Also try the full DNS name: `web.basics.svc.cluster.local`. Delete one pod (`kubectl -n basics delete pod <name>`) and watch the ReplicaSet replace it.

### Drill 2: readiness and liveness
```
kubectl apply -f manifests/d2-probes.yaml
kubectl -n basics get pods,endpoints probe-demo        # pod is Running but 0/1 Ready, endpoints empty
kubectl -n basics exec deploy/probe-demo -- touch /tmp/ready
kubectl -n basics get pods,endpoints probe-demo        # now Ready, the pod IP is in the endpoints
kubectl -n basics exec deploy/probe-demo -- rm /tmp/alive
kubectl -n basics get pods -w                          # liveness fails -> container restarted, RESTARTS 1, Ready false again
```
Answer: which probe takes a pod out of the Service, and which one restarts it? What is a startup probe for?

### Drill 3: memory limit and OOMKilled
```
kubectl apply -f manifests/d3-oom.yaml
kubectl -n basics get pod oom-demo -w                  # OOMKilled -> CrashLoopBackOff
kubectl -n basics describe pod oom-demo | grep -A6 "Last State"   # Reason: OOMKilled, Exit Code: 137
```
Answer: what is the difference between a CPU limit and a memory limit when exceeded? What are the three QoS classes and which does this pod have? (If the image cannot be pulled, that is a drill in itself.)

### Drill 5: Pending because of requests
```
kubectl apply -f manifests/d5-pending.yaml
kubectl -n basics describe pod -l app=too-big | tail -8   # "Insufficient cpu"
kubectl describe node k3s-agent-1 | grep -A8 "Allocated resources"
```
Answer: why does the scheduler look at requests and not at real usage?

Taints and tolerations:
```
kubectl taint nodes k3s-agent-1 drill=true:NoSchedule
kubectl -n basics scale deploy/web --replicas=8
kubectl -n basics get pods -o wide                     # nothing new on agent-1
kubectl taint nodes k3s-agent-1 drill=true:NoSchedule- # the trailing "-" removes the taint
kubectl -n basics scale deploy/web --replicas=3
```
Answer: taint vs nodeSelector/affinity: which one pushes pods away, which one pulls them?

### Drill 6: ConfigMap and Secret
```
kubectl apply -f manifests/d6-config.yaml
kubectl -n basics exec cfg-demo -- sh -c 'echo $GREETING; cat /etc/app/app.properties; cat /etc/secret/PASSWORD; echo'
kubectl -n basics get secret app-secret -o jsonpath='{.data.PASSWORD}' | base64 -d; echo   # base64 is encoding, not encryption
kubectl -n basics patch configmap app-config --type merge -p '{"data":{"GREETING":"changed","app.properties":"mode=changed\n"}}'
sleep 70
kubectl -n basics exec cfg-demo -- sh -c 'echo $GREETING; cat /etc/app/app.properties'
```
Expected: the FILE changes after up to about a minute, the ENVIRONMENT VARIABLE does not until the pod restarts. Answer: how do you roll a Deployment when only its ConfigMap changed? (`kubectl rollout restart`, or a checksum annotation in Helm.)

### Drill 7: RBAC
```
kubectl apply -f manifests/d7-rbac.yaml
kubectl auth can-i list pods   -n basics      --as=system:serviceaccount:basics:viewer   # yes
kubectl auth can-i delete pods -n basics      --as=system:serviceaccount:basics:viewer   # no
kubectl auth can-i list pods   -n kube-system --as=system:serviceaccount:basics:viewer   # no
kubectl auth can-i --list -n basics --as=system:serviceaccount:basics:viewer
```
Answer: Role vs ClusterRole, RoleBinding vs ClusterRoleBinding. What does a ClusterRole bound with a RoleBinding do? (Grants it only in that namespace.)

### Drill 8: drain with a PodDisruptionBudget
```
kubectl apply -f manifests/d8-pdb.yaml
kubectl -n basics scale deploy/web --replicas=3
kubectl cordon k3s-agent-2
kubectl -n basics get pods -o wide
kubectl drain k3s-agent-2 --ignore-daemonsets --delete-emptydir-data
kubectl get nodes                                # SchedulingDisabled
kubectl uncordon k3s-agent-2
```
Warning: Rancher and the ARC pods may restart if they run on that node; Rancher's UI can be unavailable for a minute or two. Do this drill after the others, not during.
Answer: cordon vs drain? What does the PDB block, and what does it NOT protect against (a node crash is not a voluntary disruption)?

## Troubleshooting game (the most valuable hour)

```
kubectl apply -f broken/all.yaml
kubectl -n broken get pods
```
Six problems. Fix them one at a time using ONLY these tools, in this order: `get pods`, `describe pod` (read the Events at the bottom), `logs` (add `--previous` for crashed containers), `get endpoints`, `get events --sort-by=.lastTimestamp`.
Rule: say the cause out loud before you fix it. When all six are Running and Ready (and `curl http://b4` works from a temp pod), open `broken/SOLUTIONS.md` and compare.

## Clean up

```
kubectl delete namespace basics broken
kubectl get nodes        # nothing tainted or cordoned
bash ~/work/onprem-k3s-training/scripts/cluster.sh stop
```
