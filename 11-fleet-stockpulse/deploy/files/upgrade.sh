# Install or upgrade the module if the backup step asked for it, then make sure the admin password is ours.
action="$(cat /work/action)"
rm -f /work/installed
if [ "$action" != none ]; then
  /entrypoint.sh odoo -d "$DB" -i stockpulse -u stockpulse --stop-after-init --no-http
  # Odoo can exit 0 when a module fails to load, so ask the database what is really installed.
fi
/entrypoint.sh odoo shell -d "$DB" --no-http <<'PY'
import os
env.ref("base.user_admin").password = os.environ["ADMIN_PASSWORD"]
module = env["ir.module.module"].search([("name", "=", "stockpulse")])
assert module.state == "installed", f"stockpulse is {module.state}"
env.cr.commit()
open("/work/installed", "w").write(module.latest_version)
PY
# The shell exits 0 even when its script fails, so check what it wrote.
if [ "$(cat /work/installed)" != "$VERSION" ]; then
  echo "database has version '$(cat /work/installed)', image is $VERSION"
  exit 1
fi
