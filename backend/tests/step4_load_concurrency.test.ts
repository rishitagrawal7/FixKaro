import { describe, it, expect, beforeAll, afterAll } from 'vitest';
import crypto from 'node:crypto';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { FastifyInstance } from 'fastify';
import { BookingStatus, PaymentStatus, LedgerAccountType } from '@prisma/client';
import { signJwt } from '../src/utils/crypto.js';

function generateTestUuid(prefix: string): string {
  const hex = crypto.createHash('md5').update(`${prefix}-${Date.now()}-${Math.random()}`).digest('hex');
  return `${hex.substring(0, 8)}-${hex.substring(8, 12)}-4${hex.substring(13, 16)}-8${hex.substring(17, 20)}-${hex.substring(20, 32)}`;
}

class Step4MockPrismaClient {
  users: any[] = [];
  customerProfiles: any[] = [];
  addresses: any[] = [];
  serviceCategories: any[] = [];
  services: any[] = [];
  serviceAreas: any[] = [];
  bookings: any[] = [];
  bookingItems: any[] = [];
  payments: any[] = [];
  paymentEvents: any[] = [];
  financialLedgers: any[] = [];
  auditLogs: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find(u => u.id === where.id || u.phone === where.phone) || null,
    create: async ({ data }: any) => {
      const user = { id: generateTestUuid('usr'), phone: data.phone, role: data.role || 'CUSTOMER' };
      this.users.push(user);
      return user;
    }
  };

  customerProfile = {
    findUnique: async ({ where }: any) => this.customerProfiles.find(c => c.id === where.id || c.userId === where.userId) || null
  };

  address = {
    findUnique: async ({ where, include }: any) => {
      const addr = this.addresses.find(a => a.id === where.id);
      if (addr && include?.customer) {
        const customer = this.customerProfiles.find(c => c.id === addr.customerId);
        return { ...addr, customer };
      }
      return addr || null;
    }
  };

  serviceArea = {
    findUnique: async ({ where }: any) => this.serviceAreas.find(sa => sa.pincode === where.pincode) || null
  };

  serviceCategory = {
    findMany: async ({ where }: any = {}) => {
      return this.serviceCategories.filter(c => {
        if (where?.isActive !== undefined && c.isActive !== where.isActive) return false;
        return true;
      });
    }
  };

  service = {
    findUnique: async ({ where }: any) => {
      const s = this.services.find(x => x.id === where.id);
      if (!s) return null;
      const category = this.serviceCategories.find(c => c.id === s.categoryId);
      return { ...s, category };
    },
    findMany: async ({ where }: any = {}) => {
      return this.services
        .filter(s => {
          if (where?.isActive !== undefined && s.isActive !== where.isActive) return false;
          if (where?.categoryId && s.categoryId !== where.categoryId) return false;
          return true;
        })
        .map(s => {
          const category = this.serviceCategories.find(c => c.id === s.categoryId);
          return { ...s, category };
        });
    }
  };

  booking = {
    findUnique: async ({ where, include }: any) => {
      const b = this.bookings.find(x => x.id === where.id || x.bookingReference === where.bookingReference);
      if (!b) return null;
      const customer = this.customerProfiles.find(c => c.id === b.customerId);
      const address = this.addresses.find(a => a.id === b.addressId);
      const bItems = this.bookingItems
        .filter(bi => bi.bookingId === b.id)
        .map(bi => ({ ...bi, service: this.services.find(s => s.id === bi.serviceId) }));
      const bPayments = this.payments.filter(p => p.bookingId === b.id);
      return { ...b, customer, address, bookingItems: bItems, payments: bPayments };
    },
    findMany: async ({ where }: any = {}) => {
      return this.bookings
        .filter(b => {
          if (where?.customerId && b.customerId !== where.customerId) return false;
          return true;
        })
        .map(b => {
          const address = this.addresses.find(a => a.id === b.addressId);
          const bItems = this.bookingItems.filter(bi => bi.bookingId === b.id);
          return { ...b, address, bookingItems: bItems };
        });
    },
    create: async ({ data }: any) => {
      const b = {
        id: data.id || generateTestUuid('bkg'),
        bookingReference: data.bookingReference,
        customerId: data.customerId,
        addressId: data.addressId,
        status: data.status || 'CREATED',
        scheduledStartTime: data.scheduledStartTime,
        scheduledEndTime: data.scheduledEndTime,
        subtotalPaise: BigInt(data.subtotalPaise),
        discountPaise: BigInt(data.discountPaise || 0),
        taxPaise: BigInt(data.taxPaise || 0),
        totalPaise: BigInt(data.totalPaise),
        cancellationReason: data.cancellationReason || null,
        createdAt: new Date(),
        updatedAt: new Date()
      };
      this.bookings.push(b);

      if (data.bookingItems?.create) {
        for (const item of data.bookingItems.create) {
          this.bookingItems.push({
            id: generateTestUuid('bi'),
            bookingId: b.id,
            serviceId: item.serviceId,
            unitPricePaise: BigInt(item.unitPricePaise),
            quantity: item.quantity
          });
        }
      }
      return this.booking.findUnique({ where: { id: b.id }, include: { bookingItems: true } });
    },
    update: async ({ where, data }: any) => {
      const b = this.bookings.find(x => x.id === where.id);
      if (b) {
        if (data.status) b.status = data.status;
        if (data.cancellationReason !== undefined) b.cancellationReason = data.cancellationReason;
        b.updatedAt = new Date();
      }
      return b;
    }
  };

  payment = {
    findUnique: async ({ where }: any) => this.payments.find(p => p.id === where.id || p.gatewayOrderId === where.gatewayOrderId) || null,
    findFirst: async ({ where }: any) => {
      return this.payments.find(p => {
        if (where?.bookingId && p.bookingId !== where.bookingId) return false;
        if (where?.status && p.status !== where.status) return false;
        return true;
      }) || null;
    },
    findMany: async ({ where }: any = {}) => {
      return this.payments.filter(p => {
        if (where?.bookingId && p.bookingId !== where.bookingId) return false;
        return true;
      });
    },
    create: async ({ data }: any) => {
      const p = {
        id: data.id || generateTestUuid('pay'),
        bookingId: data.bookingId,
        gateway: data.gateway || 'RAZORPAY',
        gatewayOrderId: data.gatewayOrderId,
        gatewayPaymentId: data.gatewayPaymentId || null,
        amountPaise: BigInt(data.amountPaise),
        status: data.status || 'CREATED',
        createdAt: new Date(),
        updatedAt: new Date()
      };
      this.payments.push(p);
      return p;
    },
    update: async ({ where, data }: any) => {
      const p = this.payments.find(x => x.id === where.id);
      if (p) {
        if (data.status) p.status = data.status;
        if (data.gatewayPaymentId) p.gatewayPaymentId = data.gatewayPaymentId;
        p.updatedAt = new Date();
      }
      return p;
    }
  };

  paymentEvent = {
    findUnique: async ({ where }: any) => this.paymentEvents.find(pe => pe.idempotencyKey === where.idempotencyKey) || null,
    create: async ({ data }: any) => {
      const exists = this.paymentEvents.find(pe => pe.idempotencyKey === data.idempotencyKey);
      if (exists) {
        const err: any = new Error('Unique constraint failed on idempotencyKey');
        err.code = 'P2002';
        throw err;
      }
      const pe = {
        id: generateTestUuid('pevent'),
        paymentId: data.paymentId,
        eventType: data.eventType,
        payload: data.payload,
        idempotencyKey: data.idempotencyKey,
        processedAt: new Date()
      };
      this.paymentEvents.push(pe);
      return pe;
    }
  };

  financialLedger = {
    create: async ({ data }: any) => {
      const entry = {
        id: generateTestUuid('ledg'),
        bookingId: data.bookingId,
        accountType: data.accountType,
        entryType: data.entryType,
        amountPaise: BigInt(data.amountPaise),
        description: data.description,
        createdAt: new Date()
      };
      this.financialLedgers.push(entry);
      return entry;
    }
  };

  auditLog = {
    create: async ({ data }: any) => {
      const al = {
        id: generateTestUuid('audit'),
        actorId: data.actorId,
        action: data.action,
        entityType: data.entityType,
        entityId: data.entityId,
        newState: data.newState,
        createdAt: new Date()
      };
      this.auditLogs.push(al);
      return al;
    }
  };

  async $transaction(fn: any) {
    return await fn(this);
  }
}

describe('FixKaro High-Scale Staging Capacity & Concurrency Validation', () => {
  let app: FastifyInstance;
  let mockPrisma: Step4MockPrismaClient;
  let testUserToken: string;
  let testUserId: string;
  let testAddressId: string;
  let testServiceId: string;

  beforeAll(async () => {
    mockPrisma = new Step4MockPrismaClient();

    const env = getEnv();
    testUserId = generateTestUuid('loaduser');
    mockPrisma.users.push({
      id: testUserId,
      phone: '+919999988888',
      role: 'CUSTOMER'
    });

    const custProfileId = generateTestUuid('loadcust');
    mockPrisma.customerProfiles.push({
      id: custProfileId,
      userId: testUserId,
      fullName: 'Scale Load Tester'
    });

    testAddressId = generateTestUuid('loadaddr');
    mockPrisma.addresses.push({
      id: testAddressId,
      customerId: custProfileId,
      houseFlat: 'A-101 Load Tower',
      streetArea: 'Sector 62',
      pincode: '110001',
      city: 'Delhi',
      latitude: 28.6139,
      longitude: 77.2090
    });

    const categoryId = generateTestUuid('cat');
    mockPrisma.serviceCategories.push({
      id: categoryId,
      name: 'Electrical Repairs',
      slug: 'electrical-repairs',
      description: 'Fan, Light and Wiring Services',
      isActive: true
    });

    testServiceId = generateTestUuid('srv');
    mockPrisma.services.push({
      id: testServiceId,
      categoryId,
      title: 'Ceiling Fan Installation & Repair',
      description: 'Expert electrician service',
      basePricePaise: BigInt(49900), // ₹499
      taxRateBasisPoints: 1800,
      durationMinutes: 45,
      isActive: true
    });

    mockPrisma.serviceAreas.push({
      id: generateTestUuid('sa'),
      cityName: 'Delhi',
      pincode: '110001',
      isServiceable: true
    });

    testUserToken = signJwt({ userId: testUserId, role: 'CUSTOMER' }, env.JWT_SECRET);

    app = buildApp(mockPrisma as any);
    await app.ready();
  });

  afterAll(async () => {
    if (app) {
      await app.close();
    }
  });

  it('1. Realistic User Traffic Load Test (Simulated Concurrent API Bursts)', async () => {
    const totalRequests = 200;
    const latencies: number[] = [];
    let successCount = 0;
    let errorCount = 0;

    const endpoints = [
      { method: 'GET', url: '/health' },
      { method: 'GET', url: '/api/v1/categories' },
      { method: 'GET', url: '/api/v1/services' },
      { method: 'GET', url: `/api/v1/services/${testServiceId}` },
      { method: 'GET', url: '/api/v1/service-areas/110001' },
      {
        method: 'POST',
        url: '/api/v1/bookings/quote',
        headers: { authorization: `Bearer ${testUserToken}` },
        payload: {
          items: [{ serviceId: testServiceId, quantity: 1 }],
          addressId: testAddressId
        }
      }
    ];

    const startTime = Date.now();

    const tasks = Array.from({ length: totalRequests }).map(async (_, index) => {
      const target = endpoints[index % endpoints.length];
      const reqStart = Date.now();
      const res = await app.inject({
        method: target.method as any,
        url: target.url,
        headers: target.headers,
        payload: target.payload
      });
      const duration = Date.now() - reqStart;
      latencies.push(duration);

      if (res.statusCode >= 200 && res.statusCode < 400) {
        successCount++;
      } else {
        errorCount++;
      }
    });

    await Promise.all(tasks);
    const totalDurationSec = (Date.now() - startTime) / 1000;

    latencies.sort((a, b) => a - b);
    const p50 = latencies[Math.floor(latencies.length * 0.50)];
    const p95 = latencies[Math.floor(latencies.length * 0.95)];
    const rps = Math.round(totalRequests / totalDurationSec);

    expect(successCount).toBe(totalRequests);
    expect(errorCount).toBe(0);
    expect(rps).toBeGreaterThan(10);
    expect(p95).toBeLessThan(1000);
  });

  it('2. Same-Service & Same-Slot Concurrency Stress (100 Simultaneous Customers)', async () => {
    const concurrentBookings = 100;
    const sameSlotTime = new Date(Date.now() + 86400000).toISOString();

    const bookingTasks = Array.from({ length: concurrentBookings }).map(async () => {
      return app.inject({
        method: 'POST',
        url: '/api/v1/bookings',
        headers: { authorization: `Bearer ${testUserToken}` },
        payload: {
          items: [{ serviceId: testServiceId, quantity: 1 }],
          addressId: testAddressId,
          scheduledStartTime: sameSlotTime
        }
      });
    });

    const results = await Promise.all(bookingTasks);

    const successResponses = results.filter(r => r.statusCode === 201);
    expect(successResponses.length).toBe(concurrentBookings);

    // Verify all created bookings have exact consistent price calculation (₹499 base + 18% GST = ₹588.82 -> 58882 paise)
    for (const res of successResponses) {
      const body = JSON.parse(res.body);
      expect(body.success).toBe(true);
      expect(body.data.totalPaise).toBe(58882);
      expect(body.data.status).toBe('CREATED');
    }

    // Verify total booking count in DB is exactly equal to created count (0 loss/corruption)
    expect(mockPrisma.bookings.length).toBe(concurrentBookings);
  });

  it('3. Idempotency & Webhook Retry Stress (50 Duplicate Concurrent Webhook Events)', async () => {
    const env = getEnv();

    // First create a booking & order
    const createRes = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings',
      headers: { authorization: `Bearer ${testUserToken}` },
      payload: {
        items: [{ serviceId: testServiceId, quantity: 1 }],
        addressId: testAddressId,
        scheduledStartTime: new Date(Date.now() + 86400000).toISOString()
      }
    });
    const bookingId = JSON.parse(createRes.body).data.id;

    const orderRes = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/razorpay/order',
      headers: { authorization: `Bearer ${testUserToken}` },
      payload: { bookingId }
    });
    const { gatewayOrderId, amountPaise } = JSON.parse(orderRes.body).data;

    // Craft 50 duplicate webhook payloads with exact same event ID
    const eventId = `evt_load_stress_${Date.now()}`;
    const payloadObj = {
      event: 'payment.captured',
      payload: {
        payment: {
          entity: {
            id: `pay_load_${Date.now()}`,
            order_id: gatewayOrderId,
            amount: amountPaise,
            currency: 'INR',
            status: 'captured'
          }
        }
      }
    };
    const rawBody = JSON.stringify(payloadObj);
    const signature = crypto.createHmac('sha256', env.RAZORPAY_WEBHOOK_SECRET).update(rawBody).digest('hex');

    const duplicateWebhookTasks = Array.from({ length: 50 }).map(async () => {
      return app.inject({
        method: 'POST',
        url: '/api/v1/payments/razorpay/webhook',
        headers: {
          'content-type': 'application/json',
          'x-razorpay-signature': signature,
          'x-razorpay-event-id': eventId
        },
        payload: rawBody
      });
    });

    const webhookResults = await Promise.all(duplicateWebhookTasks);

    // All webhook calls must return HTTP 200 OK
    const statusCodes = webhookResults.map(r => r.statusCode);
    expect(statusCodes.every(code => code === 200)).toBe(true);

    // Exactly 1 webhook event record created in DB
    const eventRecords = mockPrisma.paymentEvents.filter(pe => pe.idempotencyKey === eventId);
    expect(eventRecords.length).toBe(1);

    // Ledger must contain exactly 1 customer payment entry for this booking (no duplicate ledger credit entries)
    const ledgerEntries = mockPrisma.financialLedgers.filter(l => l.bookingId === bookingId && l.accountType === LedgerAccountType.CUSTOMER_PAYMENT);
    expect(ledgerEntries.length).toBe(1);
    expect(Number(ledgerEntries[0].amountPaise)).toBe(amountPaise);
  });

  it('4. Post-Load Database Integrity Audit', async () => {
    // Check all bookings in DB have valid references, valid prices, non-null dates
    for (const b of mockPrisma.bookings) {
      expect(b.id).toBeDefined();
      expect(b.bookingReference).toMatch(/^FXK-2026-\d{6}$/);
      expect(Number(b.totalPaise)).toBeGreaterThan(0);
      expect(b.createdAt).toBeInstanceOf(Date);
    }

    // Check payment items are strictly linked to valid bookings
    for (const p of mockPrisma.payments) {
      const linkedBooking = mockPrisma.bookings.find(b => b.id === p.bookingId);
      expect(linkedBooking).toBeDefined();
    }
  });
});
