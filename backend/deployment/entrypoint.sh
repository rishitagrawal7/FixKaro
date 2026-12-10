#!/bin/sh
set -e
echo '[entrypoint] Running Prisma production migrations...'
npx prisma migrate deploy
echo '[entrypoint] Starting FixKaro backend server...'
exec node dist/server.js
