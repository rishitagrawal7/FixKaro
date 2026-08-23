# FixKaro Environment Separation & Configuration Architecture

---

## 1. Environment Topology

| Setting | DEVELOPMENT | STAGING | PRODUCTION |
| :--- | :--- | :--- | :--- |
| **API Base URL** | `http://localhost:3000` | `https://staging-api.fixkaro.in` | `https://api.fixkaro.in` |
| **Database** | Local PostgreSQL (`fixkaro_dev`) | Staging AWS RDS (`fixkaro_staging`) | Multi-AZ AWS RDS (`fixkaro_prod`) |
| **PgBouncer Pool** | Direct connection | 50 Pool connections | 200 Pool connections |
| **Redis** | In-Memory / Local | ElastiCache Staging Cluster | ElastiCache Redis Cluster |
| **Payment Gateway** | Razorpay Test Mode (`rzp_test_...`) | Razorpay Test Sandbox | Razorpay LIVE Production (`rzp_live_...`) |
| **SMS Provider** | `DevSmsProvider` (Local Log) | Staging DLT Gateway | Production DLT SMS Gateway |
| **CORS Policy** | `*` / Localhost origins | `https://staging.fixkaro.in` | `https://fixkaro.in,https://admin.fixkaro.in` |

---

## 2. Environment Variables Schema (Names Only — No Secrets in Repo)

- `NODE_ENV` (`development` | `staging` | `production`)
- `PORT` (Default: `3000`)
- `HOST` (Default: `0.0.0.0`)
- `LOG_LEVEL` (`info` | `warn` | `error` | `debug`)
- `CORS_ORIGIN` (Comma-separated HTTPS origins)
- `DATABASE_URL` (PostgreSQL connection string via PgBouncer)
- `JWT_SECRET` (HS256 Secret Key for Auth Tokens)
- `JWT_EXPIRES_IN` (Default: `15m`)
- `REFRESH_TOKEN_EXPIRES_IN` (Default: `7d`)
- `REDIS_URL` (Redis connection string)
- `RAZORPAY_KEY_ID` (Razorpay Public Key)
- `RAZORPAY_KEY_SECRET` (Razorpay Secret Key)
- `RAZORPAY_WEBHOOK_SECRET` (Razorpay Webhook HMAC Key)
- `SMS_PROVIDER` (`development` | `production`)
- `SMS_GATEWAY_API_KEY` (DLT SMS Gateway Key)
