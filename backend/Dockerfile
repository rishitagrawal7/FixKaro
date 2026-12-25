# FixKaro Production Multi-Stage Dockerfile
# Node.js 22 LTS Alpine Base, pinned by digest (same pin as deploy/staging/docker-compose.yml; update monthly)

# --- Stage 1: Build Environment ---
FROM node:22-alpine@sha256:83d923b3c7447fd998cbada9d918d67f64efc7375a104f4ce681f0e8cd496400 AS builder
WORKDIR /app

# Install dependencies required for Prisma & Native Compilation
RUN apk add --no-cache openssl

# Install dependencies
COPY package*.json ./
COPY prisma ./prisma/
RUN npm ci

# Copy Source & Compile TypeScript
COPY . .
RUN npx prisma generate
RUN npm run build
# The two admin commands the runtime keeps, compiled so that it needs no TypeScript tooling
RUN npx tsc --outDir /app/ops --rootDir . --target ES2022 --module NodeNext --moduleResolution NodeNext \
    --esModuleInterop --skipLibCheck scripts/set-admin-password.ts scripts/reset-admin-2fa.ts

# --- Stage 2: Production Execution Runtime ---
FROM node:22-alpine@sha256:83d923b3c7447fd998cbada9d918d67f64efc7375a104f4ce681f0e8cd496400 AS runner
WORKDIR /app

ENV NODE_ENV=production

# Install OpenSSL for Prisma Runtime
RUN apk add --no-cache openssl

# Create Non-Root System User for Container Security
RUN addgroup -g 1001 -S nodejs && \
    adduser -S fastify -u 1001 -G nodejs

# Production dependencies only. The Prisma CLI (same version as the lock file) is kept for "prisma migrate"
COPY package*.json ./
# (typescript comes along as an optional peer of the Prisma client: removed)
RUN npm ci --omit=dev && rm -rf node_modules/typescript && \
    npm install -g "prisma@$(node -p "require('./package-lock.json').packages['node_modules/prisma'].version")" && \
    npm cache clean --force
# The generated client
COPY --from=builder /app/node_modules/.prisma ./node_modules/.prisma

COPY --from=builder /app/dist ./dist
COPY --from=builder /app/prisma ./prisma
# Admin commands: docker compose exec backend node ops/scripts/reset-admin-2fa.js <phone>
COPY --from=builder /app/ops ./ops

# Copy startup script
COPY deployment/entrypoint.sh ./entrypoint.sh
# Windows checkouts can add CRs, which break the script
RUN sed -i 's/\r$//' entrypoint.sh && chmod +x entrypoint.sh

USER fastify

EXPOSE 3000

# Health Check Directive (readiness verifies Postgres connectivity)
HEALTHCHECK --interval=15s --timeout=5s --start-period=30s --retries=5 \
  CMD wget --no-verbose --tries=1 --spider http://localhost:3000/ready || exit 1

# Run migrations then start server
CMD ["./entrypoint.sh"]
