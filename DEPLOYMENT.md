# FixKaro Production Deployment & Release Runbook

This document defines the authoritative, step-by-step procedures for deploying the **FixKaro Backend** and **FixKaro Admin Web** applications to production and staging environments.

---

## 1. Required Production Environment Variables

Configure the following environment variables in your server environment or secrets manager (e.g. AWS Secrets Manager, HashiCorp Vault, Kubernetes Secrets). **Do NOT hardcode these values in repository files or version control.**

| Environment Variable | Required | Description / Production Expectation |
| :--- | :--- | :--- |
| `NODE_ENV` | **Yes** | Set strictly to `production`. |
| `PORT` | **Yes** | Web server listen port (e.g., `3000` or `8080`). |
| `HOST` | **Yes** | Binding interface (e.g., `0.0.0.0`). |
| `DATABASE_URL` | **Yes** | Production PostgreSQL connection URL (e.g., `postgresql://user:pass@db.fixkaro.internal:5432/fixkaro_prod?sslmode=require`). **Must NOT point to localhost**. |
| `REDIS_URL` | Recommended | Production Redis connection URL (e.g., `rediss://:pass@redis.fixkaro.internal:6379`). |
| `JWT_SECRET` | **Yes** | Cryptographically secure random key (at least 32 characters). |
| `CORS_ORIGIN` | **Yes** | Comma-separated allowed origins (e.g., `https://admin.fixkaro.in,https://app.fixkaro.in`). **Must NOT be `*` in production**. |
| `SMS_PROVIDER` | **Yes** | Set strictly to `production` (uses SMS gateway provider). Dev mode is rejected on startup in production. |
| `SMS_SENDER_ID`, `SMS_DLT_ENTITY_ID`, `SMS_DLT_TEMPLATE_ID` | **Yes** (India) | Your DLT-registered sender, entity and template IDs. Operators drop SMS without them. |
| `SMS_OTP_TEMPLATE` | **Yes** (India) | The DLT-approved OTP text, word for word, with `{otp}` where the code goes. |
| `PAYMENT_GATEWAY_PROVIDER` | **Yes** | Set strictly to `razorpay`. Dev mode is rejected on startup in production. |
| `RAZORPAY_KEY_ID` | **Yes** | Production Razorpay Key ID (e.g., `rzp_live_...`). |
| `RAZORPAY_KEY_SECRET` | **Yes** | Production Razorpay Key Secret. |
| `RAZORPAY_WEBHOOK_SECRET` | **Yes** | Production Razorpay Webhook Signing Secret. |
| `TRUST_PROXY` | **Yes** | Number of proxies in front of the backend: `1` for nginx, `2` if a CDN such as Cloudflare is also in front. Wrong value = all users share one login rate limit. |
| `FIREBASE_PROJECT_ID` | **Yes** | `project_id` from the Firebase service-account JSON. Needed for push and uploads. |
| `FIREBASE_CLIENT_EMAIL` | **Yes** | `client_email` from the same JSON. |
| `FIREBASE_PRIVATE_KEY` | **Yes** | `private_key` from the same JSON, with `
` kept as is. Secret. |
| `FIREBASE_STORAGE_BUCKET` | **Yes** | e.g. `fixkaro-ff614.firebasestorage.app` |

### One-time setup before launch

1. **Admin passwords** (phone OTP no longer opens the admin console): run `docker exec -it fixkaro_backend_prod node ops/scripts/set-admin-password.js` (or `npm run admin:set-password` in `backend`) for every admin and staff member.
2. **Firebase service account**: Firebase console -> Project settings -> Service accounts -> Generate new private key. Put the values above in the server's secrets, never in git. The account needs permission to send FCM messages and write to the Storage bucket.
3. **Crash reporting**: Firebase console -> Crashlytics -> enable it for the customer and worker Android apps.
4. **Razorpay webhook**: point it at `https://api.fixkaro.in/api/v1/payments/razorpay/webhook` with events `payment.captured`, `payment.failed`, `order.paid` and `refund.processed`.
5. **Android signing key** (keep it and its passwords backed up; losing them means you cannot update the apps):
   `keytool -genkeypair -v -keystore android/upload-keystore.jks -alias upload -keyalg RSA -keysize 2048 -validity 10000`
   Then copy `android/key.properties.example` to `android/key.properties` and fill it in.
6. Release the new worker app together with the backend: older versions cannot send the completion PIN.

---

## 2. Database Migration & Schema Deployment

Before launching updated application server instances, execute pending database migrations using Prisma:

```bash
cd backend
npm run prisma:deploy
```

> **Note:** `npm run prisma:deploy` executes `prisma migrate deploy`, which applies all pending SQL migration files transactionally against the production database without altering history or prompting interactively.

---

## 3. Backend Build & Launch Sequence

Execute the production build and start process:

```bash
cd backend
npm run build
npm start
```

### Process Supervision & Signal Handling
- The application process registers `SIGINT` and `SIGTERM` handlers to perform graceful shutdown:
  1. Stops accepting new HTTP connections via Fastify `app.close()`.
  2. Closes database connections via `prisma.$disconnect()`.
  3. Flushes pending telemetry and logs cleanly.
- Use a standard process manager (e.g. systemd, PM2, or Docker container runtime with standard signal forwarding).

---

## 4. Admin Web Production Build & Deployment

To build the Admin Web Flutter application for production:

```bash
# Clean previous build artifacts
flutter clean

# Get dependencies
flutter pub get

# Build web application with production API URL override
flutter build web --release -t lib/admin_main.dart -o build/web_admin --dart-define=API_BASE_URL=https://api.fixkaro.in

# Customer website
# --wasm: smaller and faster on Chrome/Edge/Firefox (falls back to JS elsewhere).
# --no-web-resources-cdn: renderer served from our own host (our CSP allows only 'self' scripts).
flutter build web --release --wasm --no-web-resources-cdn -t lib/customer_web_main.dart -o build/web_customer --dart-define=API_BASE_URL=https://api.fixkaro.in
```

### Static File Serving & Deep Linking (SPA Support)
Serve the generated `build/web_admin/` and `build/web_customer/` directories using Nginx, Cloudflare Pages, or AWS S3 + CloudFront.

Nginx SPA Configuration snippet for deep-link fallback:
```nginx
server {
    listen 80;
    server_name admin.fixkaro.in;
    root /var/www/fixkaro-admin-web;

    index index.html;

    location / {
        try_files $uri $uri/ /index.html;
    }

    location /api/v1/ {
        proxy_pass http://backend-service:3000/api/v1/;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```

---

## 5. Health & Readiness Verification

After deploying, verify application status using HTTP health endpoints:

### Liveness Probe
```bash
curl -i https://api.fixkaro.in/health
# Expected: HTTP 200 OK
# Response: {"status":"ok","service":"fixkaro-backend",...}
```

### Readiness Probe (Verifies PostgreSQL DB connectivity)
```bash
curl -i https://api.fixkaro.in/ready
# Expected: HTTP 200 OK
# Response: {"status":"ready","service":"fixkaro-backend","database":"connected",...}
```

---

## 6. Rollback Procedure

In the event of a critical deployment failure:

1. **Revert Application Server Instance**: Redeploy the previous container image / release commit.
2. **Database Reversion**: Database migrations are forward-compatible. If rollback of schema changes is required, apply down-migrations carefully via `prisma migrate resolve`.
3. **Cache / State Flush**: Flush temporary invalid cache entries in Redis if needed.
4. **Verification**: Confirm `/ready` endpoint returns HTTP 200 OK.
