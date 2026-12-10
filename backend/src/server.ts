import { autoSeedCatalog } from './utils/catalog-autoseed.js';
import { PrismaClient } from '@prisma/client';
import { buildApp } from './app.js';
import { getEnv } from './config/env.js';
import { startScheduledJobs } from './jobs/scheduler.js';

// Graceful Shutdown Handler Factory
export function createGracefulShutdown(
  app: { log: any; close: () => Promise<void> },
  prisma: { $disconnect: () => Promise<void> },
  exitFn: (code: number) => void = process.exit,
  timeoutMs = 10000
) {
  let isShuttingDown = false;
  return async (signal: string) => {
    if (isShuttingDown) {
      app.log.warn(`Repeated signal ${signal} received during shutdown. Forcing immediate exit.`);
      exitFn(1);
      return;
    }
    isShuttingDown = true;
    app.log.info(`Received ${signal}. Initiating graceful shutdown...`);

    const forceExitTimer = setTimeout(() => {
      app.log.fatal(`Graceful shutdown timed out after ${timeoutMs}ms. Forcing exit.`);
      exitFn(1);
    }, timeoutMs);
    forceExitTimer.unref();

    try {
      await app.close();
      await prisma.$disconnect();
      clearTimeout(forceExitTimer);
      app.log.info('Server and Database connections closed cleanly.');
      exitFn(0);
    } catch (err) {
      clearTimeout(forceExitTimer);
      app.log.error(err, 'Error during graceful shutdown');
      exitFn(1);
    }
  };
}

export async function start() {
  const env = getEnv();
  const prisma = new PrismaClient();

  const app = buildApp(prisma);

  if (env.DEV_SKIP_OTP) {
    const warnMsg = 'DEV_SKIP_OTP ACTIVE — demo phones (+919999000001..000003) bypass OTP code check on fixkaro_test_b';
    console.warn(`\n*** WARNING: ${warnMsg} ***\n`);
    app.log.warn(warnMsg);
  }

  if (env.NODE_ENV === 'production' && !(env.FIREBASE_PROJECT_ID && env.FIREBASE_CLIENT_EMAIL && env.FIREBASE_PRIVATE_KEY && env.FIREBASE_STORAGE_BUCKET)) {
    app.log.error('FIREBASE_* is not fully set: push notifications and/or file uploads are OFF');
  }

  // Connect Database
  try {
    await prisma.$connect();
    await autoSeedCatalog(prisma);
    app.log.info('PostgreSQL Database connected successfully via Prisma');
  } catch (err) {
    app.log.error(err, 'Failed to connect to PostgreSQL Database on startup');
    if (env.NODE_ENV === 'production') {
      app.log.fatal('Aborting startup: PostgreSQL connection failed in production.');
      process.exit(1);
    }
  }

  // Graceful Shutdown Registration (Task 4)
  const shutdown = createGracefulShutdown(app, prisma);

  process.on('SIGINT', () => shutdown('SIGINT'));
  process.on('SIGTERM', () => shutdown('SIGTERM'));

  process.on('unhandledRejection', (reason) => {
    app.log.fatal({ reason }, 'Unhandled Promise Rejection caught at process level. Initiating emergency shutdown.');
    shutdown('UNHANDLED_REJECTION');
  });

  process.on('uncaughtException', (err) => {
    app.log.fatal({ err }, 'Uncaught Exception caught at process level. Initiating emergency shutdown.');
    shutdown('UNCAUGHT_EXCEPTION');
  });

  // Start Listener
  let stopScheduler: (() => void) | null = null;
  try {
    await app.listen({ port: env.PORT, host: env.HOST });
    stopScheduler = startScheduledJobs(prisma, app.log);
    app.log.info(`FixKaro Authoritative Backend running on http://${env.HOST}:${env.PORT}`);
  } catch (err) {
    stopScheduler?.();
    app.log.fatal(err, 'Error starting server');
    process.exit(1);
  }
}

// Execute start if run directly (and not in test environment)
if (process.env.NODE_ENV !== 'test') {
  start();
}
