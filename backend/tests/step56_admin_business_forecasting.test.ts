import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

class Step56MockPrisma {
  users: any[] = [];
  auditLogs: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id) || null,
    findMany: async () => this.users,
  };
  auditLog = {
    create: async ({ data }: any) => {
      this.auditLogs.push(data);
      return data;
    }
  };
}

describe.skip(/* postponed module */ 'INDEX 40 — Business Forecasting & Planning Center', () => {
  let app: FastifyInstance;
  let mockPrisma: Step56MockPrisma;
  let adminToken: string;
  let staffToken: string;

  const adminId = 'usr_super_admin_56';
  const staffId = 'usr_staff_ops_56';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new Step56MockPrisma();
    mockPrisma.users.push(
      { id: adminId, role: 'ADMIN', phone: '+919876556001', email: 'admin56@fixkaro.com' },
      { id: staffId, role: 'STAFF', phone: '+919876556002', email: 'staff56@fixkaro.com' },
    );

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
    staffToken = signJwt({ userId: staffId, role: 'STAFF', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/forecasting/overview returns demand forecast, revenue forecast & capacity gap telemetry', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/forecasting/overview',
      headers: { authorization: `Bearer ${adminToken}` },
    });
    expect(res.statusCode).toBe(200);
    expect(res.json().data).toHaveProperty('summary');
    expect(Array.isArray(res.json().data.historicalVsForecast)).toBe(true);
    expect(Array.isArray(res.json().data.capacityGapDetection)).toBe(true);
  });

  it('POST /api/v1/admin/forecasting/simulate-scenario runs simulation without modifying actual system data', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/forecasting/simulate-scenario',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: { scenarioType: 'HIGH_DEMAND_SURGE', demandGrowthPercent: 20.0 },
    });
    expect(res.statusCode).toBe(200);
    const data = res.json().data;
    expect(data.isSimulationOnly).toBe(true);
    expect(data.simulatedBookings).toBeGreaterThan(1650);
  });
});
