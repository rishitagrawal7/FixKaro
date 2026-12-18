# FixKaro Production Multi-Stage Dockerfile
# Node.js 22 LTS Alpine Base

# --- Stage 1: Build Environment ---
FROM node:22-alpine AS builder
WORKDIR /app

# Install dependencies required for Prisma & Native Compilation
RUN apk add --no-cache openssl

# Install dependencies
COPY package*.json ./
COPY prisma ./prisma/
RUN npm ci

# Copy Source & Compile TypeScript
COPY . .
RUN npm run build
RUN npx prisma generate

# --- Stage 2: Production Execution Runtime ---
FROM node:22-alpine AS runner
WORKDIR /app

ENV NODE_ENV=production

# Install OpenSSL for Prisma Runtime
RUN apk add --no-cache openssl

# Create Non-Root System User for Container Security
RUN addgroup -g 1001 -S nodejs && \
    adduser -S fastify -u 1001 -G nodejs

# Copy Built Artifacts & Production Dependencies
COPY --from=builder /app/package*.json ./
COPY --from=builder /app/node_modules ./node_modules
COPY --from=builder /app/dist ./dist
COPY --from=builder /app/prisma ./prisma
# For admin commands such as: docker exec -it fixkaro_backend_prod npm run admin:set-password
COPY --from=builder /app/scripts ./scripts
COPY --from=builder /app/src ./src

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
