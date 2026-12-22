# Kubernetes basics: interview questions

How to use: cover the answer, say yours out loud in 30 to 60 seconds, then compare. Mark what you missed.
The answers are short on purpose: they are the spine of a good answer, add an example from the lab ("in our lab...").

## Architecture
1. **Components of a cluster?** Control plane: API server (the only thing that talks to etcd), etcd (state), scheduler (picks nodes), controller-manager (runs the controllers). Nodes: kubelet (runs pods), container runtime (containerd), kube-proxy (Service rules), CNI plugin (pod network). In k3s all control plane parts run in one process; storage is SQLite or embedded etcd.
2. **What is a controller / the reconcile loop?** A loop that compares the desired state (spec in etcd) with the actual state and acts to close the gap. Deployments, ReplicaSets, Nodes and Services are all driven this way.
3. **What happens when you run `kubectl apply`?** See the 60-second version in README.md.
4. **Who talks to etcd?** Only the API server. Everything else watches the API server.
5. **What happens when the control plane is down?** Running pods keep running (kubelets and the data path work on their own), but nothing can be changed, rescheduled or scaled. In our lab: one server = single point of failure; HA needs 3 servers with embedded etcd.

## Workloads
6. **Pod?** The smallest deployable unit: one or more containers sharing a network namespace (one IP, localhost) and volumes. Pods are mortal and are not recreated by themselves.
7. **Deployment vs ReplicaSet vs Pod?** The Deployment manages ReplicaSets (one per version), the ReplicaSet keeps N identical pods alive. A rollout creates a new ReplicaSet and scales the old one down; rollback scales the old one up again.
8. **Rolling update settings?** `maxSurge` (extra pods allowed) and `maxUnavailable` (pods allowed to be missing). With `maxUnavailable: 0` and a failing readiness probe, the rollout stalls and the old pods keep serving.
9. **StatefulSet vs Deployment?** Stable pod names (`db-0`), stable per-pod storage (`volumeClaimTemplates`), ordered start and stop, usually with a headless Service. Use it for databases. In the lab we saw that a `db-0` pod with a local-path volume does NOT fail over: the data is on the dead node.
10. **DaemonSet? Job? CronJob?** DaemonSet: one pod per node (log agents, CNI, the ARC listener is not one). Job: run to completion. CronJob: a Job on a schedule.
11. **Init containers and sidecars?** Init containers run to completion, in order, before the app containers (migrations, waiting for a dependency). Sidecars run next to the app (proxy, log shipper).
12. **Pod phases and container states?** Pod: Pending, Running, Succeeded, Failed, Unknown. Container: Waiting (reason: ImagePullBackOff, CrashLoopBackOff...), Running, Terminated (reason: OOMKilled, Completed...).
13. **What is a label and a selector? Annotations?** Labels are key/value tags used by selectors (Services, ReplicaSets, NetworkPolicies). Annotations carry non-identifying metadata. A Service selecting the wrong label is a classic bug (drill b4).

## Networking
14. **Service types?** ClusterIP (internal, default), NodePort (port on every node), LoadBalancer (cloud or ServiceLB in k3s), ExternalName (DNS alias). Headless (`clusterIP: None`) returns the pod IPs directly.
15. **How does a Service find its pods?** By label selector; the matching Ready pods are listed in EndpointSlices; kube-proxy turns that into iptables or IPVS rules. A Service with no endpoints means: selector mismatch or no Ready pods.
16. **How does DNS work?** CoreDNS. `svc.namespace.svc.cluster.local`; pods get a search path, so `web` works inside the same namespace. `ndots:5` makes external names try several suffixes first.
17. **Ingress?** Rules for HTTP(S) routing (host and path to Services), implemented by an ingress controller (Traefik in k3s, ingress-nginx elsewhere). TLS is terminated there. Gateway API is the newer, more expressive successor.
18. **NetworkPolicy?** By default all pods can talk to all pods. A policy selects pods and allows only listed traffic, but it only works if the CNI enforces it (k3s ships an enforcement controller).
19. **Pod-to-pod across nodes?** Every pod gets a cluster-routable IP; the CNI (Flannel VXLAN in the lab, UDP 8472) carries it between nodes.

## Configuration and secrets
20. **ConfigMap vs Secret?** Both inject configuration as env vars or files. Secrets are only base64-encoded (not encrypted); protect them with RBAC, encryption at rest, or an external store (Vault, External Secrets).
21. **Does a changed ConfigMap reach the pod?** Mounted files update after a delay (about a minute); env vars do not until the pod restarts. A Deployment does not roll by itself: `kubectl rollout restart` or a checksum annotation.
22. **Helm vs Kustomize?** Helm: templated packages (charts), releases with history and rollback. Kustomize: patches over plain YAML, no templating.

## Resources and scheduling
23. **Requests vs limits?** Requests are what the scheduler reserves; limits are the cap at runtime. CPU over the limit is throttled; memory over the limit is OOMKilled (exit 137).
24. **QoS classes?** Guaranteed (requests = limits for all containers), Burstable, BestEffort (nothing set). Under node pressure BestEffort is evicted first.
25. **A pod is Pending. Why?** `describe pod` Events: insufficient CPU or memory (requests), untolerated taint, node selector or affinity that nothing matches, unbound PVC, or a quota.
26. **Taints/tolerations vs nodeSelector/affinity?** Taints repel pods from nodes unless tolerated (NoSchedule, PreferNoSchedule, NoExecute). Selectors and affinity attract pods to nodes. Use both to dedicate nodes.
27. **Other scheduling tools?** Topology spread constraints (spread across zones/nodes/architectures), pod anti-affinity, priority classes and preemption.
28. **HPA?** Scales replicas on metrics (usually CPU as a percentage of the REQUEST), needs metrics-server and requests set. Roughly desired = ceil(current x currentMetric / targetMetric). VPA changes requests; Cluster Autoscaler/Karpenter adds nodes.
29. **ResourceQuota and LimitRange?** Quota caps the total of a namespace (pods, CPU, memory). LimitRange sets per-container defaults and bounds. With a CPU/memory quota, pods without limits are rejected unless a LimitRange provides defaults (we hit this in the Rancher project exercise).
30. **PodDisruptionBudget?** Limits voluntary disruptions (drain, upgrades): "keep at least N available". It does not protect against a node crash.
31. **Cordon vs drain?** Cordon: no new pods. Drain: cordon plus evict the pods (respecting PDBs).
32. **A node dies. What happens?** After the node-monitor grace period it is NotReady; pods get the `not-ready` toleration for 300 s by default, then they are evicted and recreated elsewhere (Deployments). The Node object stays unless a cloud controller or autoscaler removes it.

## Probes
33. **Liveness, readiness, startup?** Readiness failing removes the pod from Service endpoints. Liveness failing restarts the container. Startup holds the other two off for slow starters. A bad liveness probe can cause restart storms.

## Storage
34. **PV, PVC, StorageClass?** The PVC is the request, the PV is the volume, the StorageClass creates PVs on demand (dynamic provisioning). Access modes: RWO, ROX, RWX. `reclaimPolicy` decides what happens to the data after the PVC is deleted. k3s default class: local-path (node-local, no failover).

## Security
35. **RBAC?** Role (namespaced) or ClusterRole (cluster-wide) lists verbs on resources; a RoleBinding or ClusterRoleBinding grants it to users, groups or ServiceAccounts. Deny by default. Test with `kubectl auth can-i --as=...`.
36. **ServiceAccount?** An identity for pods. Pods get a short-lived projected token; disable automounting when the pod does not call the API.
37. **Pod hardening?** `securityContext`: runAsNonRoot, readOnlyRootFilesystem, drop capabilities, no privilege escalation; Pod Security Standards (privileged, baseline, restricted) enforced per namespace. In the lab the ARC runners use dind, which is privileged: a trade-off to name.
38. **Image security?** Pin tags or digests, scan images, private registry with imagePullSecrets, minimal base images.

## Operations and troubleshooting
39. **Debug order for a broken pod?** `get pods` -> `describe pod` (Events) -> `logs` (`--previous`) -> `exec` or `kubectl debug` -> `get events` -> node level (`describe node`, kubelet logs).
40. **What do these states mean?** ImagePullBackOff: wrong image/tag or no credentials. CrashLoopBackOff: the container keeps exiting (read the previous logs). OOMKilled: memory limit exceeded. CreateContainerConfigError: a referenced ConfigMap or Secret is missing. Pending: not scheduled. Running but 0/1: readiness failing.
41. **Service not reachable?** Check endpoints, selector labels, targetPort versus containerPort, readiness, NetworkPolicy, then DNS from a temp pod.
42. **Upgrading a cluster?** Control plane first, then nodes one at a time (cordon, drain, upgrade, uncordon); respect version skew; back up etcd first.
43. **Backups?** etcd snapshots (k3s: `k3s etcd-snapshot`) plus manifests in git; for apps, volume snapshots or app-level backups.
44. **CRDs and operators?** A CRD adds a new resource type; an operator is a controller for it. Fleet, ARC and Rancher in the lab all work this way.
45. **How do you do zero-downtime deploys?** Readiness probes, rolling update with `maxUnavailable: 0`, enough replicas, a PDB, graceful shutdown (`terminationGracePeriodSeconds`, preStop), and spreading across nodes.

## Scenarios (talk through them)
- "Pods are fine but users see 503": think readiness, endpoints, ingress backend, selector, targetPort.
- "A deploy made the app slower": check requests/limits (CPU throttling), HPA, the new image, `rollout undo` first, investigate afterwards.
- "One node is NotReady": kubelet, container runtime, disk or memory pressure, network, then what happens to its pods and storage.
- "A secret was committed to git": rotate it first, then clean up; think about external secret stores.
- "Design a cluster for 3 teams": namespaces (or separate clusters), quotas, RBAC, network policies, ingress, GitOps, monitoring.
