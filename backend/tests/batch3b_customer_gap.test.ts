import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import { PrismaClient } from '@prisma/client';
import { signJwt } from '../src/utils/crypto.js';
import { buildApp } from '../src/app.js';
import { uniquePhone, uniqueCode, cleanupCreatedPhones } from './helpers/unique-values.js';

const prisma = new PrismaClient();
const JWT_SECRET = process.env.JWT_SECRET || 'super_secret_change_me_in_production_min_32_chars';

let app: any;
let customerAccessToken: string;
let customerUserId: string;
let testCategoryId1: string;
let testCategoryId2: string;
let testServiceId1: string;
let testServiceId2: string;
let testPincode: string;

function makeJwt(userId: string, role: string = 'CUSTOMER') {
  return signJwt({ userId, role }, JWT_SECRET, 3600);
}

beforeAll(async () => {
  app = buildApp(prisma);
  await app.ready();

  const phone = uniquePhone();
  const user = await prisma.user.create({
    data: {
      phone,
      role: 'CUSTOMER',
      isActive: true,
      customerProfile: {
        create: {
          fullName: 'Batch 3B Customer',
          referralCode: uniqueCode('B3B'),
        },
      },
    },
    include: { customerProfile: true },
  });
  customerUserId = user.id;
  customerAccessToken = makeJwt(customerUserId);

  const cat1 = await prisma.serviceCategory.create({
    data: {
      name: `Cat 3B A ${Date.now()}`,
      slug: `cat-3b-a-${Date.now()}`,
      isActive: true,
    },
  });
  testCategoryId1 = cat1.id;

  const cat2 = await prisma.serviceCategory.create({
    data: {
      name: `Cat 3B B ${Date.now()}`,
      slug: `cat-3b-b-${Date.now()}`,
      isActive: true,
    },
  });
  testCategoryId2 = cat2.id;

  const s1 = await prisma.service.create({
    data: {
      title: `Service 3B One ${Date.now()}`,
      categoryId: testCategoryId1,
      basePricePaise: 29900n,
      inclusions: 'Component diagnosis\nWire repair\nTesting',
      exclusions: 'Replacement parts\nWall chipping',
      visitingPolicy: '₹99 standard inspection visit charge applies if service is cancelled at doorstep.',
      faqsJson: JSON.stringify([
        { question: 'Is spare part cost included?', answer: 'No, spare parts are charged separately as per MRP.' },
        { question: 'What warranty is provided?', answer: '30-day FixKaro rework guarantee.' }
      ]),
      isActive: true,
    },
  });
  testServiceId1 = s1.id;

  const s2 = await prisma.service.create({
    data: {
      title: `Service 3B Two ${Date.now()}`,
      categoryId: testCategoryId2,
      basePricePaise: 49900n,
      isActive: true,
    },
  });
  testServiceId2 = s2.id;

  testPincode = `${Math.floor(100000 + Math.random() * 899999)}`;
  await (prisma as any).serviceArea.create({
    data: {
      pincode: testPincode,
      cityName: 'Delhi',
      isServiceable: true,
      supportedCategoryIds: testCategoryId1,
    },
  });
});

afterAll(async () => {
  try {
    await (prisma as any).customerFavorite.deleteMany({ where: { customerId: customerUserId } });
    await prisma.service.deleteMany({ where: { id: { in: [testServiceId1, testServiceId2] } } });
    await (prisma as any).serviceArea.deleteMany({ where: { pincode: testPincode } });
    await prisma.serviceCategory.deleteMany({ where: { id: { in: [testCategoryId1, testCategoryId2] } } });
    await prisma.user.deleteMany({ where: { id: customerUserId } });
  } catch (_) {}
  await cleanupCreatedPhones(prisma);
  await prisma.$disconnect();
});

describe('Batch 3B: Customer Gap Fill Vitest Tests', () => {
  it('2.3: GET /api/v1/services filters by pincode supportedCategoryIds', async () => {
    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/services?pincode=${testPincode}`,
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.zoneFiltered).toBe(true);

    const serviceIds = body.data.map((s: any) => s.id);
    expect(serviceIds).toContain(testServiceId1);
    expect(serviceIds).not.toContain(testServiceId2);
  });

  it('3.2: GET /api/v1/services/:id returns enriched inclusions, exclusions, visitingPolicy, faqs, reviews', async () => {
    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/services/${testServiceId1}`,
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.id).toBe(testServiceId1);
    expect(body.data.inclusions).toEqual(['Component diagnosis', 'Wire repair', 'Testing']);
    expect(body.data.exclusions).toEqual(['Replacement parts', 'Wall chipping']);
    expect(body.data.visitingPolicy).toContain('₹99 standard inspection');
    expect(body.data.faqs).toHaveLength(2);
    expect(body.data.faqs[0].question).toBe('Is spare part cost included?');
    expect(Array.isArray(body.data.reviews)).toBe(true);
  });

  it('3.3: POST & GET /api/v1/customer/favorites requires auth and persists favorites', async () => {
    const unauthRes = await app.inject({
      method: 'POST',
      url: `/api/v1/customer/favorites/${testServiceId1}`,
    });
    expect(unauthRes.statusCode).toBe(401);

    const addRes = await app.inject({
      method: 'POST',
      url: `/api/v1/customer/favorites/${testServiceId1}`,
      headers: {
        authorization: `Bearer ${customerAccessToken}`,
      },
    });
    expect(addRes.statusCode).toBe(200);
    const addBody = JSON.parse(addRes.body);
    expect(addBody.success).toBe(true);
    expect(addBody.data.serviceId).toBe(testServiceId1);
    expect(addBody.data.saved).toBe(true);

    const getRes = await app.inject({
      method: 'GET',
      url: '/api/v1/customer/favorites',
      headers: {
        authorization: `Bearer ${customerAccessToken}`,
      },
    });
    expect(getRes.statusCode).toBe(200);
    const getBody = JSON.parse(getRes.body);
    expect(getBody.success).toBe(true);
    const ids = getBody.data.map((f: any) => f.serviceId);
    expect(ids).toContain(testServiceId1);
  });

  it('3.3: DELETE /api/v1/customer/favorites/:serviceId removes favorite', async () => {
    const delRes = await app.inject({
      method: 'DELETE',
      url: `/api/v1/customer/favorites/${testServiceId1}`,
      headers: {
        authorization: `Bearer ${customerAccessToken}`,
      },
    });
    expect(delRes.statusCode).toBe(200);
    const delBody = JSON.parse(delRes.body);
    expect(delBody.success).toBe(true);
    expect(delBody.data.saved).toBe(false);

    const getRes = await app.inject({
      method: 'GET',
      url: '/api/v1/customer/favorites',
      headers: {
        authorization: `Bearer ${customerAccessToken}`,
      },
    });
    const getBody = JSON.parse(getRes.body);
    const ids = getBody.data.map((f: any) => f.serviceId);
    expect(ids).not.toContain(testServiceId1);
  });
});
