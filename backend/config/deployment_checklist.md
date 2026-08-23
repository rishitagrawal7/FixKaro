# FixKaro Operational Deployment & Disaster Recovery Checklist

---

## 1. Pre-Deployment Infrastructure Checklist
- [x] Docker Container built with multi-stage non-root user (`backend/Dockerfile`).
- [x] Fastify stateless backend verified across multiple instances.
- [x] Health probe (`/health`) & Readiness probe (`/ready`) hardened against internal trace leaks.
- [x] PgBouncer transaction pooling configured (`backend/config/pgbouncer.ini`).
- [x] Nginx Load Balancer & WAF rules configured (`backend/config/nginx_waf_lb.conf`).
- [x] Kubernetes HPA autoscaling policies defined (`backend/config/hpa_autoscaling.yaml`).
- [x] Kubernetes Deployment & Service manifests verified (`backend/config/k8s_deployment.yaml`).

---

## 2. Database & Migration Safety
- [ ] Run Prisma migration non-destructively: `npx prisma migrate deploy` against staging DB.
- [ ] Confirm PostgreSQL WAL archiving & automated daily snapshots (30-day retention).
- [ ] Verify database indexes on `bookings(customer_id, status)`, `payments(booking_id)`, and `users(phone)`.

---

## 3. Disaster Recovery & Rollback Procedure
1. **Automated Rollback**: Execute `kubectl rollout undo deployment/fixkaro-backend -n fixkaro-prod`.
2. **Database Point-In-Time Restore (PITR)**: AWS RDS Console → Restore to target timestamp prior to incident.
3. **Graceful Shutdown**: Fastify traps `SIGTERM`/`SIGINT`, closes listening sockets, drains active HTTP requests within 10s, and disconnects Prisma pools cleanly.

---

## 4. Flutter Release Build Configuration
- [ ] Update `lib/core/network/api_client.dart` base URL parameter from development to production HTTPS domain (`https://api.fixkaro.in`).
- [ ] Obfuscate release binary using `flutter build apk --obfuscate --split-debug-info=build/app/outputs/symbols`.
- [ ] Confirm 0 hardcoded development API keys or local hostnames in release build assets.
