import { mkdirSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { DEV_UPLOADS_DIR } from '../src/services/file-storage.service.js';

/** Photos saved by local development uploads can be viewed, and nothing outside that folder can. */
describe('Local development uploads', () => {
  const saved = process.env.NODE_ENV;
  let app: FastifyInstance;
  const prisma = new PrismaClient();
  const rel = `test-proof/${Date.now()}/photo.jpg`;

  beforeAll(async () => {
    process.env.NODE_ENV = 'development';
    mkdirSync(path.dirname(path.join(DEV_UPLOADS_DIR, rel)), { recursive: true });
    writeFileSync(path.join(DEV_UPLOADS_DIR, rel), Buffer.from([0xff, 0xd8, 0xff, 0xd9]));
    app = buildApp(prisma);
    await app.ready();
  });

  afterAll(async () => {
    await app.close();
    await prisma.$disconnect();
    process.env.NODE_ENV = saved;
  });

  it('serves a saved upload', async () => {
    const res = await app.inject({ method: 'GET', url: `/dev/uploads/${rel}` });
    expect(res.statusCode).toBe(200);
    expect(res.headers['content-type']).toBe('image/jpeg');
  });

  it('refuses paths outside the uploads folder', async () => {
    for (const url of ['/dev/uploads/../../etc/hosts', '/dev/uploads/%2e%2e/%2e%2e/windows/win.ini', '/dev/uploads/nope.jpg']) {
      expect((await app.inject({ method: 'GET', url })).statusCode).toBe(404);
    }
  });
});
