# Solutions (do not open before you tried)

| App | Symptom | How to find it | Cause | Fix |
|---|---|---|---|---|
| b1 | `ImagePullBackOff` / `ErrImagePull` | `kubectl -n broken describe pod -l app=b1` -> Events: "manifest unknown" | Typo in the tag (`alpne`) | `kubectl -n broken set image deploy/b1 web=nginx:1.27-alpine` |
| b2 | `CrashLoopBackOff` | `kubectl -n broken logs deploy/b2 --previous` -> "No such file" | The command reads a file that does not exist; exit code 1 | Remove the `cat`, or mount a ConfigMap at `/etc/app` (see drill 6) |
| b3 | `Pending` | `describe pod`: "0/3 nodes are available: Insufficient memory" | Request of 64Gi is larger than any node | Lower the request: `kubectl -n broken patch deploy b3 --type=json -p '[{"op":"replace","path":"/spec/template/spec/containers/0/resources/requests/memory","value":"64Mi"}]'` |
| b4 | Pods Running and Ready, but `curl http://b4` from another pod fails | `kubectl -n broken get endpoints b4` is `<none>` | Service selector `app: b4` does not match pod label `app: b4-web` | Fix the selector: `kubectl -n broken patch svc b4 -p '{"spec":{"selector":{"app":"b4-web"}}}'` |
| b5 | `CreateContainerConfigError` | `describe pod`: configmap "b5-config" not found | The ConfigMap referenced by the env var does not exist | `kubectl -n broken create configmap b5-config --from-literal=MODE=demo`, then the pod starts by itself |
| b6 | `Running` but `0/1` Ready, never in endpoints | `describe pod`: "Readiness probe failed ... connection refused" | Probe checks port 8080, nginx listens on 80 | Patch the probe port to 80 |

The order of commands that finds almost everything: `get pods` -> `describe pod` (read Events at the bottom) -> `logs` (and `--previous`) -> `get endpoints` / `get events --sort-by=.lastTimestamp`.
