# FixKaro Production Backend Foundation (Step 1)

Authoritative backend service for the FixKaro home-services marketplace built with Node.js, TypeScript, Fastify, PostgreSQL, and Prisma ORM.

## Backend Directory Structure

```
backend/
├── prisma/
│   ├── schema.prisma        # Authoritative PostgreSQL schema & data models
│   └── seed.ts              # Local development seed data script
├── src/
│   ├── config/
│   │   └── env.ts           # Environment schema validation (Zod)
│   ├── routes/
│   │   └── health.ts        # /health (liveness) & /ready (readiness) endpoints
│   ├── app.ts               # Fastify application bootstrap & CORS/Error handling
│   └── server.ts            # Server entrypoint & graceful shutdown listeners
├── tests/
│   └── app.test.ts          # Vitest integration tests for health & config
├── .env.example             # Safe environment variable configuration template
├── package.json             # NPM dependencies & scripts
├── tsconfig.json            # TypeScript compiler configuration
└── README.md                # Backend documentation
```

## Environment Variables

Copy `.env.example` to `.env` before running the backend:

```bash
cp .env.example .env
```

| Variable | Description | Default / Example |
| :--- | :--- | :--- |
| `NODE_ENV` | Environment stage (`development`, `test`, `production`) | `development` |
| `PORT` | HTTP Server Port | `3000` |
| `HOST` | HTTP Server Host Interface | `0.0.0.0` |
| `LOG_LEVEL` | Pino Logger Level | `info` |
| `CORS_ORIGIN` | Allowed CORS origin | `*` |
| `DATABASE_URL` | PostgreSQL connection string | `postgresql://postgres:postgres@localhost:5432/fixkaro_db?schema=public` |
| `REDIS_URL` | Redis connection URL (Infrastructure ready) | `redis://localhost:6379` |
| `JWT_SECRET` | Secret key for JWT verification | `super_secret_development_key...` |

## Local PostgreSQL Setup Guide

1. Ensure PostgreSQL (version 15+) is installed and running locally or via Docker:
   ```bash
   docker run --name fixkaro-postgres -e POSTGRES_PASSWORD=postgres -e POSTGRES_DB=fixkaro_db -p 5432:5432 -d postgres:16-alpine
   ```
2. Configure `DATABASE_URL` in `.env` matching your PostgreSQL credentials.

## Prisma Database Commands

```bash
# Generate Prisma Client types
npm run prisma:generate

# Run versioned migrations (Create/apply SQL migrations)
npm run prisma:migrate

# Seed development database with categories, services, and PIN codes
npm run prisma:seed
```

## Running Backend Tests & Typechecks

```bash
# Run TypeScript compilation check
npm run typecheck

# Run Vitest unit & health integration tests
npm test

# Build production dist/
npm run build

# Start backend in development mode with auto-reload
npm run dev
```

## Intentionally Deferred to Step 2+

As per the approved architectural decision blueprint, the following items are **intentionally deferred**:

1. **Authentication & OTP Engine (Step 2):** Phone OTP generation, SMS provider integration, JWT issuance, session management in Redis.
2. **REST API Feature Routes (Step 2):** User profile CRUD, Service Catalog lookup routes, Category listing API.
3. **Razorpay & Payment Webhooks (Step 3):** Payment intent creation, Razorpay order generation, HMAC webhook verification, refund processing.
4. **Booking State Machine & Concurrency Engine (Step 3):** Transactional booking creation, row-level locking (`SELECT FOR UPDATE`), worker dispatch matching queues.
5. **Flutter Client Refactoring (Step 4):** Connecting Flutter app repositories to production REST APIs.
