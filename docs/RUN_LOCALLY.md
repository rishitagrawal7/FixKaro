# Run FixKaro Locally

## 10-Line Quickstart

1. Open `C:\FixKaro\fixkaro_app` in VS Code.
2. Ensure PostgreSQL is running (local dev DB `fixkaro_test_b` only; never `fixkaro`).
3. Run `.\scripts\dev\preflight.ps1` to verify Node, npm, Flutter, Chrome, `.env`, DB, and ports.
4. Press **Ctrl+Shift+B** to start the backend and all four static web apps in parallel and open their URLs in Chrome.
5. **Customer Web**: `http://127.0.0.1:8080`
6. **Admin Web**: `http://127.0.0.1:8081`
7. **Worker App**: `http://127.0.0.1:8082`
8. **Customer Mobile-Layout**: `http://127.0.0.1:8083`
9. Reset demo accounts/bookings anytime: `.\scripts\dev\reset_demo.ps1`
10. Stop all started windows/processes: `.\scripts\dev\stop_all.ps1`

## Demo Credentials (`fixkaro_test_b`)

| Role | Identifier / Phone | Password / OTP | Notes |
| --- | --- | --- | --- |
| **Admin** | `admin@fixkaro.local` / `DemoAdmin#2026` | Password login required (`ADMIN_LOGIN_REQUIRED`) | Operations Admin (`+919999000001` seeded) |
| **Worker** | `+919999000002` | Dev OTP (`SMS_PROVIDER=dev_test`) | Ramesh Sharma — KYC Verified, Online, Gwalior (`474001`–`474004`) |
| **Customer 1** | `+919999000003` | Dev OTP (`SMS_PROVIDER=dev_test`) | Priya Verma — Lashkar (`474001`) |
| **Customer 2** | `+919999000004` | Dev OTP (`SMS_PROVIDER=dev_test`) | Amit Gupta — City Centre (`474002`) |

### Where Dev OTPs Appear
- **Backend PowerShell window & log**: `scripts/dev/.state/backend.log`
- **Dev OTP endpoint** (when `NODE_ENV=development` and `SMS_PROVIDER=dev_test`):
  `GET http://127.0.0.1:3000/dev/otp?phone=%2B919999000002`
  *(Disabled automatically when `NODE_ENV=production`.)*
- **Temporary Dev OTP Skip (optional)**: pass `.\scripts\dev\start_all.ps1 -SkipOtp` (or `-Fast -SkipOtp`) to set `DEV_SKIP_OTP=true` for that run only. Only works when `NODE_ENV != production`, `DATABASE_URL` points to `fixkaro_test_b`, and the phone is one of `+919999000001`, `+919999000002`, `+919999000003`. **WARNING: Never enable `DEV_SKIP_OTP` on a deployed or production server.**

## Serving Mode: Built Static (`-Mode static`, default) vs `flutter run` (`-Mode dev`)

`start_all.ps1` uses `-Mode static` (`flutter build web` + `scripts/dev/spa_server.mjs` with SPA fallback) by default, with incremental build caching (`scripts/dev/.state/build_*.stamp`). Pass `-Mode dev` to run `flutter run -d web-server` for hot restart during active UI editing.

| Metric | Built Static (`spa_server.mjs`, default) | `flutter run -d web-server` (`-Mode dev`) |
| --- | --- | --- |
| Stack startup (cached) | **20.2s–21.6s** total (all 5 services ready) | HTTP binds in ~2.8s, first-request DDC compile happens on browser open |
| Browser load to interactive | **2.6s–6.4s** across all 4 apps | Slower first load per app due to unbundled DDC modules |
| Process memory (per web app) | **140.7–146.3 MB** (PowerShell + Node static server) | Higher due to 4 concurrent Dart VM / `flutter_tools` watchers |

## Common Errors & Fixes

| Error | Cause | Fix |
| --- | --- | --- |
| **Port in use (3000, 8080–8083)** | Previous backend/web server still running | Run `.\scripts\dev\stop_all.ps1` (or `Stop-Process -Id <PID> -Force` shown by `preflight.ps1`). |
| **DB not running / unreachable** | PostgreSQL Windows service stopped | Run `Start-Service postgresql-x64-18` (or your PostgreSQL service name from `preflight.ps1`). |
| **Migration drift / schema error** | Local DB schema behind current branch | In `backend/`: `npx prisma migrate deploy` (or `npx prisma migrate reset` on `fixkaro_test_b` only). |
| **OTP invalid or rate-limited (429)** | Too many OTP requests or stale OTP row for demo phone | Run `.\scripts\dev\reset_demo.ps1` to clear `otp_verifications` and `rate_limit_records` for demo phones. |
| **Stale Flutter web bundle** | Browser cache or skipped rebuild | Run `.\scripts\dev\start_all.ps1 -ForceBuild` and hard-refresh Chrome (`Ctrl+Shift+R`). |
| **CORS / API connection error** | Wrong `API_BASE_URL` (e.g. trailing `/api/v1`) or `CORS_ORIGIN` mismatch | Keep `API_BASE_URL=http://127.0.0.1:3000` (no `/api/v1` suffix) and `NODE_ENV=development`. |

## Running Tests

### Backend (`backend/`)
```powershell
cd backend
npx tsc --noEmit
npm run build
npm test
```

### Flutter (`C:\FixKaro\fixkaro_app`)
```powershell
flutter analyze --no-fatal-infos
flutter test
```

## VS Code Integration

1. Open folder `C:\FixKaro\fixkaro_app` (or your local checkout) in VS Code.
2. Install recommended extensions when prompted (see `.vscode/extensions.json`: Dart, Flutter, Prisma, ESLint, GitLens, Vitest Explorer).
3. Start the entire stack with **Ctrl+Shift+B** (or **Terminal > Run Task > `FixKaro: Start All`**).
4. What the terminal panels show when healthy:
   - **`FixKaro: Prepare`**: dependency/build hash skips or builds, then the local demo seed.
   - **`FixKaro: Backend (3000)`** and each web task run in their own terminal panel.
   - **`FixKaro: Open Apps`**: HTTP 200 for backend health and each app URL, then opens the four URLs in Chrome.
   - **Individual app tasks** (if you restart one app alone):
     - `FixKaro: Backend (3000)`: Fastify listening on `0.0.0.0:3000`.
     - `FixKaro: Customer Web (8080)`: `[spa_server] Serving .../build/web_customer at http://127.0.0.1:8080`.
     - `FixKaro: Admin Web (8081)`: `[spa_server] Serving .../build/web_admin at http://127.0.0.1:8081`.
     - `FixKaro: Worker App (8082)`: `[spa_server] Serving .../build/web_worker at http://127.0.0.1:8082`.
     - `FixKaro: Customer Mobile (8083)`: `[spa_server] Serving .../build/web_customer_mobile at http://127.0.0.1:8083`.
5. Stop everything: **Terminal > Run Task > `FixKaro: Stop All`** (or `.\scripts\dev\stop_all.ps1`).
6. Debugging in Chrome: open **Run and Debug (`Ctrl+Shift+D`)** and select **`FixKaro: All`** (or any individual Chrome / Flutter Debug config in `.vscode/launch.json`).
7. Folder-open autostart is disabled by default; start the stack manually with **Ctrl+Shift+B**.

## Local Dev Guards & Safety
- **Seed & DB guards**: `backend/src/utils/dev-db-guard.ts` (`assertSafeLocalDevEnvironment`) is enforced in `backend/prisma/seed.ts`, `backend/prisma/seed_gwalior_pilot.ts` (live writes), and `backend/prisma/seed_demo.ts` (requires `NODE_ENV !== 'production'` and `DATABASE_URL` pointing to `fixkaro_test_b` / allowed local test DBs).
- **Dev payment signing on Web**: `POST /dev/payments/sign-dev-order` (`backend/src/routes/dev.routes.ts`) returns HTTP 403 unless `NODE_ENV !== 'production'` and `PAYMENT_GATEWAY_PROVIDER=dev`, and only signs `order_dev_*` orders.
- **Local dev file uploads**: `backend/src/services/file-storage.service.ts` writes to `os.tmpdir()/fixkaro-dev-uploads` and `worker.controller.ts` accepts `http://127.0.0.1` / `http://localhost` proof URLs **only** when `NODE_ENV === 'development'`. Production/staging/test still require Firebase Storage + HTTPS URLs.

