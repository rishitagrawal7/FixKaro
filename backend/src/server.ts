import { PrismaClient } from '@prisma/client';
import { buildApp } from './app.js';
import { getEnv } from './config/env.js';

async function start() {
  const env = getEnv();
  const prisma = new PrismaClient();

  const app = buildApp(prisma);

  // Connect Database
  try {
    await prisma.$connect();
    app.log.info('PostgreSQL Database connected successfully via Prisma');
  } catch (err) {
    app.log.error(err, 'Failed to connect to PostgreSQL Database on startup');
    if (env.NODE_ENV === 'production') {
      app.log.fatal('Aborting startup: PostgreSQL connection failed in production.');
      process.exit(1);
    }
  }

  // Graceful Shutdown Registration (Task 4)
  let isShuttingDown = false;
  const shutdown = async (signal: string) => {
    if (isShuttingDown) {
      app.log.warn(`Shutdown already in progress. Ignoring duplicate signal: ${signal}`);
      return;
    }
    isShuttingDown = true;
    app.log.info(`Received ${signal}. Initiating graceful shutdown...`);
    try {
      await app.close();
      await prisma.$disconnect();
      app.log.info('Server and Database connections closed cleanly.');
      process.exit(0);
    } catch (err) {
      app.log.error(err, 'Error during graceful shutdown');
      process.exit(1);
    }
  };

  process.on('SIGINT', () => shutdown('SIGINT'));
  process.on('SIGTERM', () => shutdown('SIGTERM'));

  process.on('unhandledRejection', (reason) => {
    app.log.error({ reason }, 'Unhandled Promise Rejection caught at process level');
  });

  process.on('uncaughtException', (err) => {
    app.log.fatal({ err }, 'Uncaught Exception caught at process level. Initiating emergency shutdown.');
    shutdown('UNCAUGHT_EXCEPTION');
  });

  // Start Listener
  try {
    await app.listen({ port: env.PORT, host: env.HOST });
    app.log.info(`FixKaro Authoritative Backend running on http://${env.HOST}:${env.PORT}`);
  } catch (err) {
    app.log.fatal(err, 'Error starting server');
    process.exit(1);
  }
}

// Execute start if run directly
start();
