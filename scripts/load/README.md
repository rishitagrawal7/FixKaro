# FixKaro Backend Load Test (`scripts/load/`)

Runs concurrent `autocannon` scenarios against the real Fastify + PostgreSQL backend using test-only rate-limit env overrides (`NODE_ENV=test`, `DEV_SKIP_OTP=true`, `TEST_RATE_LIMIT_MULTIPLIER=100000`, `TEST_DISABLE_OTP_COOLDOWN=true`) against `fixkaro_test_load`.

## Scenarios
- **200 concurrent customers**: OTP request/verify, `GET /api/v1/services`, `POST /api/v1/bookings`, `GET /api/v1/bookings/:id/tracking`
- **50 concurrent workers**: `GET /api/v1/worker/jobs/eligible`, `POST /api/v1/worker/jobs/:id/accept`
- **10 concurrent admins**: `GET /api/v1/admin/today`

## Usage
```powershell
cd backend
npm run build
cd ..
# Full 10-minute run (default DURATION_SECONDS=600)
node scripts/load/run_load.mjs

# Quick smoke run (30s)
$env:DURATION_SECONDS="30"; node scripts/load/run_load.mjs
```
