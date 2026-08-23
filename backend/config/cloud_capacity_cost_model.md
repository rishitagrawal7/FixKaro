# FixKaro Production Capacity & Cost Engineering Model

> [!NOTE]
> All infrastructure figures, instance counts, and cost ranges are estimated calculations based on standard cloud provider resource tiers (e.g. AWS / GCP).

---

## Stage 1: 10,000 Concurrent Users (DAU Peak ~50k)
- **Target RPS**: ~250 RPS
- **Backend Infrastructure**: 2 - 4 Stateless Fastify Instances (2 vCPU, 4GB RAM)
- **Database Layer**: Managed PostgreSQL (db.m6g.large - 2 vCPU, 8GB RAM, 100 max connections)
- **Connection Pool**: Integrated Prisma Pool / PgBouncer instance (max 50 DB connections)
- **Redis Cluster**: Single Node Redis (cache.t4g.small - 1.37GB RAM) for rate limits & queue
- **Load Balancer**: AWS ALB / Nginx Gateway with WAF (100 req/sec limit)
- **Estimated Monthly Cloud Cost**: ~$250 - $400 / month

---

## Stage 2: 100,000 Concurrent Users (DAU Peak ~500k)
- **Target RPS**: ~2,500 RPS
- **Backend Infrastructure**: 8 - 16 Stateless Fastify Instances (4 vCPU, 8GB RAM)
- **Database Layer**: Managed PostgreSQL High-Availability Cluster (db.m6g.xlarge - 4 vCPU, 16GB RAM)
- **Connection Pool**: Dedicated PgBouncer Pool (Transaction mode, 150 DB connections, 5,000 client conn)
- **Redis Cluster**: Redis Sentinel Cluster (2 Nodes, 6GB RAM) for BullMQ queues & distributed rate limits
- **Load Balancer**: Multi-AZ Application Load Balancer with Cloudflare WAF DDoS Protection
- **Estimated Monthly Cloud Cost**: ~$1,200 - $2,000 / month

---

## Stage 3: 500,000 Concurrent Users (DAU Peak ~2.5M)
- **Target RPS**: ~12,500 RPS
- **Backend Infrastructure**: 32 - 64 Stateless Fastify Pods (8 vCPU, 16GB RAM) managed by Kubernetes HPA
- **Database Layer**: Primary PostgreSQL (db.m6g.4xlarge - 16 vCPU, 64GB RAM) + 2 Read Replicas
- **Connection Pool**: Dual PgBouncer Clusters (Transaction mode, 300 DB connections)
- **Redis Cluster**: Redis Sharded Cluster (4 Nodes, 13GB RAM per node)
- **Load Balancer**: Cloud Load Balancer + Anycast CDN Edge WAF
- **Estimated Monthly Cloud Cost**: ~$5,000 - $8,500 / month

---

## Stage 4: 1,000,000 Target Capacity (1M Users)
- **Target RPS**: ~25,000 RPS
- **Backend Infrastructure**: 64 - 128 Stateless Fastify Pods (Auto-scaling on 70% CPU / 500 RPS per pod)
- **Database Layer**: Enterprise Managed PostgreSQL Primary (32 vCPU, 128GB RAM) + 4 Read Replicas
- **Connection Pool**: High-Availability PgBouncer Mesh (max 10,000 client conn)
- **Redis Cluster**: Enterprise Redis Cluster (8 Nodes, 26GB RAM) for async notifications & queueing
- **Load Balancer**: Distributed Cloudflare / AWS Shield WAF + ALB Cluster
- **Major Cost Drivers**:
  1. Database Compute & Storage IOPS (~45%)
  2. Compute Node Clusters / Kubernetes Pods (~35%)
  3. Load Balancer & Data Egress (~15%)
  4. Observability & Logging Ingestion (~5%)
- **Estimated Monthly Cloud Cost**: ~$12,000 - $18,000 / month

---

> [!IMPORTANT]
> **EXTERNAL SETUP REQUIRED**: The above configurations (`pgbouncer.ini`, `nginx_waf_lb.conf`, `hpa_autoscaling.yaml`) and cost models are fully engineered and saved in `backend/config/`. Deploying these resources requires active cloud staging credentials (AWS / GCP / Kubernetes cluster).
