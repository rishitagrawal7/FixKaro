import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { monitorEventLoopDelay, performance } from 'node:perf_hooks';
import { getEnv, setEnvForTesting } from '../../backend/dist/config/env.js';
import { buildApp } from '../../backend/dist/app.js';
import { createGracefulShutdown } from '../../backend/dist/server.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const backendDir = path.resolve(__dirname, '../../backend');
const require = createRequire(path.join(backendDir, 'package.json'));
const { PrismaClient } = require('@prisma/client');

getEnv();
const PORT = Number(process.env.LOAD_PORT || 4010);
setEnvForTesting({
  PORT,
  LOG_LEVEL: 'error',
  DEV_SKIP_OTP: true,
});

const perfEnabled = process.env.PERF_PROFILE === '1';
const perfOutPath = process.env.PERF_OUT || path.join(__dirname, '.perf_profile.json');

const prisma = new PrismaClient(
  perfEnabled ? { log: [{ emit: 'event', level: 'query' }] } : undefined
);

function percentile(arr, p) {
  if (!arr.length) return 0;
  const sorted = [...arr].sort((a, b) => a - b);
  const idx = Math.min(sorted.length - 1, Math.floor((p / 100) * sorted.length));
  return +sorted[idx].toFixed(2);
}

function stats(arr) {
  if (!arr.length) return { count: 0, p50: 0, p95: 0, p99: 0, max: 0 };
  const sorted = [...arr].sort((a, b) => a - b);
  return {
    count: sorted.length,
    p50: percentile(sorted, 50),
    p95: percentile(sorted, 95),
    p99: percentile(sorted, 99),
    max: +sorted[sorted.length - 1].toFixed(2),
  };
}

const queryDurations = [];
// Total time per query shape, to see which queries slow down as the tables grow
const byQuery = new Map();
const poolProbeDurations = [];
const routeDurations = {
  workerEligible: [],
  workerAccept: [],
  adminToday: [],
};

let eld = null;
let probeTimer = null;

if (perfEnabled) {
  eld = monitorEventLoopDelay({ resolution: 10 });
  eld.enable();

  prisma.$on('query', (e) => {
    if (queryDurations.length < 50000) queryDurations.push(e.duration);
    const shape = String(e.query).replace(/\$\d+/g, '?').replace(/\s+/g, ' ').slice(0, 220);
    const q = byQuery.get(shape) ?? { count: 0, totalMs: 0, maxMs: 0 };
    q.count++; q.totalMs += e.duration; q.maxMs = Math.max(q.maxMs, e.duration);
    byQuery.set(shape, q);
  });

  probeTimer = setInterval(async () => {
    const t0 = performance.now();
    try {
      await prisma.$queryRaw`SELECT 1`;
      poolProbeDurations.push(performance.now() - t0);
    } catch {}
    writePerfSummary();
  }, 250);
}

function writePerfSummary() {
  if (!perfEnabled) return;
  const summary = {
    eventLoopLagMs: eld
      ? {
          p50: +(eld.percentile(50) / 1e6).toFixed(2),
          p95: +(eld.percentile(95) / 1e6).toFixed(2),
          p99: +(eld.percentile(99) / 1e6).toFixed(2),
          max: +(eld.max / 1e6).toFixed(2),
        }
      : null,
    dbQueryMs: stats(queryDurations),
    topQueriesByTotalMs: [...byQuery.entries()]
      .sort((a, b) => b[1].totalMs - a[1].totalMs)
      .slice(0, 10)
      .map(([query, q]) => ({ query, count: q.count, totalMs: q.totalMs, avgMs: +(q.totalMs / q.count).toFixed(2), maxMs: q.maxMs })),
    poolProbeMs: stats(poolProbeDurations),
    routesMs: {
      workerEligible: stats(routeDurations.workerEligible),
      workerAccept: stats(routeDurations.workerAccept),
      adminToday: stats(routeDurations.adminToday),
    },
  };
  fs.writeFileSync(perfOutPath, JSON.stringify(summary, null, 2));
}

async function main() {
  await prisma.$connect();
  const app = buildApp(prisma);

  if (perfEnabled) {
    app.addHook('onResponse', async (request, reply) => {
      const url = request.url;
      const ms = reply.elapsedTime;
      if (url.startsWith('/api/v1/worker/jobs/eligible')) routeDurations.workerEligible.push(ms);
      else if (url.includes('/api/v1/worker/jobs/') && url.endsWith('/accept')) routeDurations.workerAccept.push(ms);
      else if (url.startsWith('/api/v1/admin/today')) routeDurations.adminToday.push(ms);
    });
  }

  const shutdown = createGracefulShutdown(app, prisma);
  process.on('SIGTERM', () => {
    if (probeTimer) clearInterval(probeTimer);
    writePerfSummary();
    if (eld) eld.disable();
    void shutdown('SIGTERM');
  });
  process.on('SIGINT', () => {
    if (probeTimer) clearInterval(probeTimer);
    writePerfSummary();
    if (eld) eld.disable();
    void shutdown('SIGINT');
  });

  await app.listen({ port: PORT, host: '0.0.0.0' });
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
