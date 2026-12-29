# 11 Fleet: stockpulse (Odoo + PostgreSQL) on ds-1

Chain: merge in `stockpulse` -> `release` workflow -> image `ghcr.io/israserg/stockpulse:<version>` -> pull request here
that moves the pin in `deploy/fleet.yaml` -> you merge -> Fleet deploys to `ds-1`.

```
deploy/        Helm chart + fleet.yaml (the version pin)
deploy/files/  the two scripts that run before Odoo starts
gitrepo.yaml   applied on the Rancher cluster; targets ds-1
```

What happens on every start of the Odoo pod:

| Step | New database | Same version | New version |
|---|---|---|---|
| `backup` | nothing | nothing | `pg_dump` to the backups volume (last 5 kept) |
| `upgrade` | installs the module | sets the admin password | upgrades the module |

If `upgrade` fails, Odoo does **not** start: the app is down until you move the pin to a good version. A failed
upgrade leaves the database as it was.

## First install

On `ds-1` (`ssh rocky@<ds-1 ip>`), create the namespace and the passwords. They exist only in the cluster:

```bash
sudo /usr/local/bin/k3s kubectl create namespace stockpulse
sudo /usr/local/bin/k3s kubectl -n stockpulse create secret generic stockpulse-secrets --from-literal=db-password="$(openssl rand -hex 16)" --from-literal=admin-password="$(openssl rand -hex 12)"
```

Then push this folder, and on your laptop (Rancher `local` cluster):

```bash
KUBECONFIG=~/.kube/k3s-training.yaml kubectl apply -f ~/work/onprem-k3s-training/11-fleet-stockpulse/gitrepo.yaml
KUBECONFIG=~/.kube/k3s-training.yaml kubectl -n fleet-default get gitrepo,bundledeployment -A
```

The first start takes a few minutes (image pull, module install). On `ds-1`:

```bash
sudo /usr/local/bin/k3s kubectl -n stockpulse get pods
sudo /usr/local/bin/k3s kubectl -n stockpulse logs deploy/stockpulse -c backup
```

## Open the app

Nothing is exposed publicly. From the laptop, this tunnels `http://127.0.0.1:8079` to the app:

```bash
ssh -t -L 8079:127.0.0.1:8079 rocky@<ds-1 ip> sudo /usr/local/bin/k3s kubectl -n stockpulse port-forward svc/stockpulse 8079:80
```

User `admin`, password:

```bash
ssh rocky@<ds-1 ip> "sudo /usr/local/bin/k3s kubectl -n stockpulse get secret stockpulse-secrets -o jsonpath='{.data.admin-password}' | base64 -d"
```

## Go back a version

- **The upgrade failed:** revert the pin commit. The database was not changed.
- **The upgrade succeeded but the version is bad:** moving the pin back is not enough, because the upgrade may have
  changed tables. Find the file name in the `backup` log (`backup written: ...`), then commit both values in
  `fleet.yaml` and push:

```yaml
  values:
    image:
      tag: "19.0.1.2.0"
    restoreFrom: "20261229-201221-v19.0.1.2.0.dump"
```

The backup is restored once (a `.restored` marker stops a repeat). Data entered after that backup is lost; the
database as it was just before the restore is saved as `...-before-restore.dump`. Attachments (the filestore volume)
are not part of the backup.

## Limits

One replica, no TLS or ingress, and backups sit on the same node as the database: losing `ds-1` loses both.
