#!/bin/sh
set -e
# Auto-migrate is opt-in (default OFF) so destructive migrations never run without an explicit pre-deploy backup.
if [ "${AUTO_MIGRATE_ON_BOOT:-false}" = "true" ]; then
  echo '[entrypoint] AUTO_MIGRATE_ON_BOOT=true: running Prisma production migrations...'
  npx prisma migrate deploy
else
  echo '[entrypoint] Skipping auto-migrate on boot (run deploy/staging/migrate.sh after backup).'
fi
echo '[entrypoint] Starting FixKaro backend server...'
exec node dist/server.js
