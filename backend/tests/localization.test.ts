import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { FastifyInstance } from 'fastify';
import { buildApp } from '../src/app.js';
import { signJwt } from '../src/utils/crypto.js';
import { getEnv } from '../src/config/env.js';

class MockPrisma {
  users: any[] = [];
  auditLogs: any[] = [];
  locales: any[] = [];
  translationKeys: any[] = [];
  accessibilityData: any = {
    id: 'access_default',
    maxFontScale: 2.0,
    highContrastDefault: false,
    screenReaderAriaEnabled: true,
    voiceGuidanceSupported: true,
  };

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

  localeRecord = {
    findMany: async () => this.locales,
    findUnique: async ({ where }: any) => this.locales.find(l => l.code === where.code || l.id === where.id) || null,
    upsert: async ({ where, create, update }: any) => {
      const idx = this.locales.findIndex(l => l.code === where.code);
      if (idx !== -1) {
        this.locales[idx] = { ...this.locales[idx], ...update };
        return this.locales[idx];
      } else {
        const record = { id: `loc_${Date.now()}`, ...create };
        this.locales.push(record);
        return record;
      }
    },
  };

  translationKey = {
    findMany: async (args?: any) => {
      let list = [...this.translationKeys];
      if (args?.where?.category) {
        list = list.filter(k => k.category === args.where.category);
      }
      return list;
    },
    findUnique: async ({ where }: any) => this.translationKeys.find(k => k.key === where.key || k.id === where.id) || null,
    upsert: async ({ where, create, update }: any) => {
      const idx = this.translationKeys.findIndex(k => k.key === where.key);
      if (idx !== -1) {
        this.translationKeys[idx] = { ...this.translationKeys[idx], ...update };
        return this.translationKeys[idx];
      } else {
        const record = { id: `tk_${Date.now()}`, ...create };
        this.translationKeys.push(record);
        return record;
      }
    },
    delete: async ({ where }: any) => {
      const idx = this.translationKeys.findIndex(k => k.id === where.id);
      if (idx !== -1) {
        return this.translationKeys.splice(idx, 1)[0];
      }
      throw new Error('Key not found');
    },
  };

  accessibilityConfigModel = {
    findFirst: async () => this.accessibilityData,
    upsert: async ({ create, update }: any) => {
      this.accessibilityData = {
        ...this.accessibilityData,
        ...update,
        ...create,
      };
      return this.accessibilityData;
    },
  };

  // Delegate for prisma.accessibilityConfig
  get accessibilityConfig() {
    return this.accessibilityConfigModel;
  }
}

describe.skip(/* postponed module */ 'INDEX 61 - ACCESSIBILITY & LOCALIZATION CENTER TEST SUITE', () => {
  let app: FastifyInstance;
  let mockPrisma: MockPrisma;
  let adminToken: string;
  let createdKeyId: string;

  const adminId = 'usr_admin_loc_61';

  beforeAll(async () => {
    const env = getEnv();
    mockPrisma = new MockPrisma();
    mockPrisma.users.push({
      id: adminId,
      role: 'ADMIN',
      phone: '+919999616161',
      email: 'localization.admin@fixkaro.com'
    });

    app = await buildApp(mockPrisma as any);
    adminToken = signJwt({ userId: adminId, role: 'ADMIN', isWorker: false }, env.JWT_SECRET, 3600);
  });

  afterAll(async () => {
    await app.close();
  });

  it('GET /api/v1/admin/localization/dashboard returns metrics overview', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/localization/dashboard',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.supportedLanguagesCount).toBeDefined();
    expect(body.data.fallbackLanguage).toBe('en');
  });

  it('GET /api/v1/admin/localization/locales returns supported languages', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/localization/locales',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(Array.isArray(body.data)).toBe(true);
  });

  it('POST /api/v1/admin/localization/locales adds a new supported language (Tamil)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/localization/locales',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        code: 'ta',
        name: 'Tamil',
        isDefault: false,
        isActive: true,
        direction: 'LTR'
      }
    });
    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.code).toBe('ta');
    expect(body.data.name).toBe('Tamil');
  });

  it('POST /api/v1/admin/localization/keys adds a new translation key with values', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/admin/localization/keys',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        key: 'checkout.book_now',
        category: 'checkout',
        defaultText: 'Book Now',
        translations: {
          en: 'Book Now',
          hi: 'এখন বুক করুন / अभी बुक करें',
          ta: 'இப்போதே பதிவு செய்யுங்கள்'
        },
        description: 'Primary CTA button label on service details page'
      }
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.key).toBe('checkout.book_now');
    createdKeyId = body.data.id;
  });

  it('GET /api/v1/admin/localization/keys returns registered translation keys', async () => {
    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/localization/keys',
      headers: { authorization: `Bearer ${adminToken}` }
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(body.data.length).toBeGreaterThan(0);
    const foundKey = body.data.find((item: any) => item.key === 'checkout.book_now');
    expect(foundKey).toBeDefined();
  });

  it('GET /api/v1/admin/localization/missing returns missing translation detection list', async () => {
    // Add key with missing 'ta' translation via API
    await app.inject({
      method: 'POST',
      url: '/api/v1/admin/localization/keys',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        key: 'profile.logout',
        category: 'profile',
        defaultText: 'Log Out',
        translations: { en: 'Log Out', hi: 'लॉग आउट' } // Missing 'ta'
      }
    });

    const res = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/localization/missing',
      headers: { authorization: `Bearer ${adminToken}` }
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
    expect(Array.isArray(body.data)).toBe(true);
    const missingProfileKey = body.data.find((item: any) => item.key === 'profile.logout');
    expect(missingProfileKey).toBeDefined();
    expect(missingProfileKey.missingLocales).toContain('ta');
  });

  it('GET & PATCH /api/v1/admin/localization/accessibility updates accessibility config', async () => {
    const getRes = await app.inject({
      method: 'GET',
      url: '/api/v1/admin/localization/accessibility',
      headers: { authorization: `Bearer ${adminToken}` }
    });
    expect(getRes.statusCode).toBe(200);

    const patchRes = await app.inject({
      method: 'PATCH',
      url: '/api/v1/admin/localization/accessibility',
      headers: { authorization: `Bearer ${adminToken}` },
      payload: {
        maxFontScale: 2.5,
        highContrastDefault: true,
        screenReaderAriaEnabled: true,
        voiceGuidanceSupported: true,
      }
    });

    expect(patchRes.statusCode).toBe(200);
    const body = patchRes.json();
    expect(body.success).toBe(true);
    expect(body.data.maxFontScale).toBe(2.5);
    expect(body.data.highContrastDefault).toBe(true);
  });

  it('DELETE /api/v1/admin/localization/keys/:id removes key from registry', async () => {
    const res = await app.inject({
      method: 'DELETE',
      url: `/api/v1/admin/localization/keys/${createdKeyId}`,
      headers: { authorization: `Bearer ${adminToken}` }
    });

    expect(res.statusCode).toBe(200);
    const body = res.json();
    expect(body.success).toBe(true);
  });
});
