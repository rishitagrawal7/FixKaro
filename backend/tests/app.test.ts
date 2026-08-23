import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { FastifyInstance } from 'fastify';

describe('FixKaro Backend Foundation Tests', () => {
  let app: FastifyInstance;

  beforeAll(async () => {
    app = buildApp();
    await app.ready();
  });

  afterAll(async () => {
    if (app) {
      await app.close();
    }
  });

  it('validates environment configuration correctly', () => {
    const env = getEnv();
    expect(env).toBeDefined();
    expect(env.NODE_ENV).toBeDefined();
    expect(env.PORT).toBeGreaterThan(0);
  });

  it('GET /health returns liveness status 200 OK', async () => {
    const response = await app.inject({
      method: 'GET',
      url: '/health'
    });

    expect(response.statusCode).toBe(200);
    const body = JSON.parse(response.body);
    expect(body.status).toBe('ok');
    expect(body.service).toBe('fixkaro-backend');
    expect(body.timestamp).toBeDefined();
    expect(body.uptime).toBeGreaterThanOrEqual(0);
  });

  it('GET /ready returns readiness status (503 when DB uninitialized, 200 when ready)', async () => {
    const response = await app.inject({
      method: 'GET',
      url: '/ready'
    });

    // Without an active DB client connection passed to buildApp, /ready responds 503 Service Unavailable safely
    expect([200, 503]).toContain(response.statusCode);
    const body = JSON.parse(response.body);
    expect(body.service).toBe('fixkaro-backend');
    expect(body.database).toBeDefined();
  });

  it('returns structured 404 for non-existent routes', async () => {
    const response = await app.inject({
      method: 'GET',
      url: '/non-existent-route-xyz'
    });

    expect(response.statusCode).toBe(404);
    const body = JSON.parse(response.body);
    expect(body.error).toBeDefined();
    expect(body.error.code).toBe('NOT_FOUND');
    expect(body.error.requestId).toBeDefined();
  });

  it('injects x-request-id header into responses', async () => {
    const response = await app.inject({
      method: 'GET',
      url: '/health'
    });

    expect(response.headers['x-request-id']).toBeDefined();
  });
});
