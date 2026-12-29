# Runs before every start of Odoo. Writes /work/action (install, upgrade or none); dumps the database before an upgrade.
until pg_isready -q -h "$PGHOST" -U "$PGUSER"; do echo "waiting for PostgreSQL"; sleep 3; done
query() { psql -d "$1" -v ON_ERROR_STOP=1 -tAc "$2"; }
# Restore on request (values: restoreFrom), once per file. The current database is dumped first.
if [ -n "$RESTORE_FROM" ] && [ ! -f "/backups/$RESTORE_FROM.restored" ]; then
  test -f "/backups/$RESTORE_FROM" || { echo "no such backup: $RESTORE_FROM"; ls /backups; exit 1; }
  if [ "$(query postgres "select 1 from pg_database where datname = '$DB'")" = 1 ]; then
    pg_dump -Fc -f "/backups/$(date -u +%Y%m%d-%H%M%S)-before-restore.dump" "$DB"
  fi
  dropdb --if-exists --force "$DB"
  createdb "$DB"
  pg_restore --exit-on-error -d "$DB" "/backups/$RESTORE_FROM"
  touch "/backups/$RESTORE_FROM.restored"
  echo "restored: $RESTORE_FROM"
fi
installed=""
exists="$(query postgres "select 1 from pg_database where datname = '$DB'")"
if [ "$exists" = 1 ] && [ "$(query "$DB" "select to_regclass('ir_module_module') is not null")" = t ]; then
  installed="$(query "$DB" "select latest_version from ir_module_module where name = 'stockpulse' and state <> 'uninstalled'")"
fi
if [ -z "$installed" ]; then
  action=install
elif [ "$installed" = "$VERSION" ]; then
  action=none
else
  action=upgrade
  file="/backups/$(date -u +%Y%m%d-%H%M%S)-v$installed.dump"
  pg_dump -Fc -f "$file.part" "$DB"
  mv "$file.part" "$file"
  echo "backup written: $file"
  ls -1 /backups/*.dump | sort -r | tail -n +"$((KEEP + 1))" | while read -r old; do rm -f "$old"; done
fi
echo "installed: ${installed:-nothing}, image: $VERSION, action: $action"
echo "$action" > /work/action
