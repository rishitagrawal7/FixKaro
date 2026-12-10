# FixKaro Minimal Staging Environment Setup

This guide describes the minimal staging stack required to run FixKaro end-to-end (Backend API, PostgreSQL 15, HTTPS reverse proxy, and S3-compatible object storage) and verify it with `backend/scripts/day1_smoke_test.sh`.

> [!NOTE]
> This is documentation only — no resources are provisioned automatically.

---

## 1. Minimal Staging Architecture

| Component | Recommended Minimal Service | Purpose |
|---|---|---|
| **Compute / Backend** | 1× Container VM / Cloud Run / ECS Fargate (1 vCPU, 1–2 GB RAM) | Runs Fastify Node.js API (`backend/dist/server.js`) on port `3000` |
| **Database** | Managed PostgreSQL 15 (or Docker `postgres:15-alpine` with persistent volume) | Primary store + DB-backed rate limits (`RateLimitRecord`) & advisory locks |
| **HTTPS / Reverse Proxy** | Caddy 2 or Nginx + Certbot (or Cloud Load Balancer TLS) | Terminates TLS (`https://staging-api.fixkaro.in`), forwards `X-Forwarded-For`, `TRUST_PROXY=1` |
| **Object Storage (S3)** | AWS S3 / Cloudflare R2 / MinIO bucket (private, Block Public Access ON) | Stores worker KYC documents (`kyc/*`) & job proof photos (`proofs/*`) |
| **Static Web Hosting** | Netlify / Cloudflare Pages / Nginx static root | Serves `build/web` for Customer Web (`staging.fixkaro.in`) & Admin Web (`staging-admin.fixkaro.in`) |

---

## 2. Step-by-Step Setup

### Step 1: Provision PostgreSQL 15 & Create Database
1. Provision a PostgreSQL 15 instance with TLS (`sslmode=require`).
2. Create the staging database and user:
   ```sql
   CREATE USER fixkaro_staging WITH PASSWORD '<STRONG_PASSWORD>';
   CREATE DATABASE fixkaro_staging OWNER fixkaro_staging;
   ```

### Step 2: Provision Private S3-Compatible Bucket
1. Create a private bucket (e.g. `fixkaro-staging-media`) with **Block All Public Access = ON** and server-side encryption (AES-256) enabled.
2. Create an IAM user/role with permissions `s3:PutObject`, `s3:GetObject`, `s3:DeleteObject` scoped to `arn:aws:s3:::fixkaro-staging-media/*`.

### Step 3: Configure Staging Environment Variables
Create a secrets file / Secret Manager config for the backend container (see `docs/LAUNCH_CHECKLIST.md` §1 for full reference):

```dotenv
NODE_ENV=production
PORT=3000
HOST=0.0.0.0
LOG_LEVEL=info
TRUST_PROXY=1
ADVANCED_MODULES=false

DATABASE_URL=postgresql://fixkaro_staging:<STRONG_PASSWORD>@<DB_HOST>:5432/fixkaro_staging?schema=public&sslmode=require
CORS_ORIGIN=https://staging.fixkaro.in,https://staging-admin.fixkaro.in

# Generate with: openssl rand -base64 48 / 32 / -hex 32
JWT_SECRET=<MIN_32_CHAR_SECRET>
FIELD_ENCRYPTION_KEY=<BASE64_32_BYTE_AES_KEY>
SIGNED_URL_SECRET=<HEX_32_BYTE_HMAC_SECRET>

# Payment Gateway (Razorpay Test Mode for Staging)
PAYMENT_GATEWAY_PROVIDER=razorpay
RAZORPAY_KEY_ID=rzp_test_<KEY_ID>
RAZORPAY_KEY_SECRET=<TEST_SECRET>
RAZORPAY_WEBHOOK_SECRET=<WEBHOOK_SECRET>

# SMS Provider (production or staging SMS sandbox)
SMS_PROVIDER=production
SMS_GATEWAY_URL=<PROVIDER_URL>
SMS_API_KEY=<PROVIDER_API_KEY>
SMS_SENDER_ID=FIXKRO

# S3 Storage
S3_BUCKET=fixkaro-staging-media
S3_REGION=ap-south-1
AWS_ACCESS_KEY_ID=<IAM_KEY>
AWS_SECRET_ACCESS_KEY=<IAM_SECRET>
```

### Step 4: Build & Migrate the Backend Container
```bash
cd backend
npm ci
npx prisma generate
npx prisma migrate deploy
npm run build
```

Optional one-time pilot seed (edit `backend/prisma/pilot_config.json` first):
```bash
PILOT_ADMIN_PHONE=+919999999999 \
PILOT_ADMIN_EMAIL=admin@staging.fixkaro.in \
PILOT_ADMIN_PASSWORD='<STRONG_ADMIN_PASSWORD>' \
npx tsx prisma/seed_gwalior_pilot.ts
```

Start the container:
```bash
node dist/server.js
```

### Step 5: Configure HTTPS Reverse Proxy (Caddy Example)
```caddyfile
staging-api.fixkaro.in {
    reverse_proxy 127.0.0.1:3000
}
```
Verify TLS and readiness:
```bash
curl -fsS https://staging-api.fixkaro.in/health
curl -fsS https://staging-api.fixkaro.in/ready
```

### Step 6: Build & Host Staging Web Frontends
```bash
# Customer Web (--wasm + self-hosted renderer: see DEPLOYMENT.md)
flutter build web --release --wasm --no-web-resources-cdn -t lib/customer_web_main.dart \
  --dart-define=API_BASE_URL=https://staging-api.fixkaro.in \
  --dart-define=RAZORPAY_KEY_ID=rzp_test_<KEY_ID>

# Admin Web
flutter build web --release -t lib/admin_main.dart \
  --dart-define=API_BASE_URL=https://staging-api.fixkaro.in
```
Upload each `build/web/` output to its static host (`staging.fixkaro.in` and `staging-admin.fixkaro.in`).

---

## 3. Running `day1_smoke_test.sh` Against Staging

Once staging is live and seeded:

```bash
BASE_URL=https://staging-api.fixkaro.in \
TEST_PHONE=+919999999999 \
bash backend/scripts/day1_smoke_test.sh
```

The script verifies:
1. `GET /health` and `GET /ready` return HTTP `200`.
2. Public catalog (`GET /api/v1/services`) and serviceability check return `200`.
3. Auth OTP request + verification flow responds cleanly without `5xx`.
4. Protected admin routes reject unauthenticated/customer tokens with `401`/`403`.
