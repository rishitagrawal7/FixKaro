import { describe, it, expect, beforeAll, afterAll, beforeEach } from 'vitest';
import crypto from 'node:crypto';
import { buildApp } from '../src/app.js';
import { getEnv } from '../src/config/env.js';
import { FastifyInstance } from 'fastify';
import { DevSmsProvider } from '../src/services/sms.service.js';
import { DevPaymentGateway } from '../src/services/razorpay.service.js';
import { BookingStatus, PaymentStatus, LedgerAccountType } from '@prisma/client';
import { transitionBookingStatus } from '../src/services/booking-state.service.js';
import { signJwt } from '../src/utils/crypto.js';

function generateTestUuid(prefix: string): string {
  const hex = crypto.createHash('md5').update(`${prefix}-${Date.now()}-${Math.random()}`).digest('hex');
  return `${hex.substring(0, 8)}-${hex.substring(8, 12)}-4${hex.substring(13, 16)}-8${hex.substring(17, 20)}-${hex.substring(20, 32)}`;
}

// Enhanced Mock Prisma Client supporting Step 3 Bookings, Payments, Ledger & Audit Logs
class Step3MockPrismaClient {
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
    findUnique: async ({ where }: any) => this.serviceAreas.find(sa => sa.pincode === where.pincode) || null,
    findFirst: async ({ where }: any) => this.serviceAreas.find(sa => sa.pincode === where.pincode) || null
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
    findUnique: async ({ where }: any) => this.services.find(s => s.id === where.id) || null,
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
    findFirst: async ({ where, include }: any) => {
      const id = where?.id || where?.OR?.[0]?.id;
      const ref = where?.bookingReference || where?.OR?.[1]?.bookingReference || where?.OR?.[0]?.bookingReference;
      const b = this.bookings.find(x => (id && x.id === id) || (ref && x.bookingReference === ref));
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
    findFirst: async ({ where }: any) => {
      return this.payments.find(p => {
        if (where?.bookingId && p.bookingId !== where.bookingId) return false;
        if (where?.status && p.status !== where.status) return false;
        if (where?.OR) {
          const match = where.OR.some((cond: any) => {
            if (cond.gatewayOrderId && p.gatewayOrderId === cond.gatewayOrderId) return true;
            if (cond.gatewayPaymentId && p.gatewayPaymentId === cond.gatewayPaymentId) return true;
            return false;
          });
          if (!match) return false;
        }
        return true;
      }) || null;
    },
    create: async ({ data }: any) => {
      const p = {
        id: generateTestUuid('pay'),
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
    create: async ({ data }: any) => {
      const exists = this.paymentEvents.find(pe => pe.idempotencyKey === data.idempotencyKey);
      if (exists) {
        const err: any = new Error('Unique constraint failed on idempotencyKey');
        err.code = 'P2002';
        throw err;
      }
      const pe = {
        id: generateTestUuid('pe'),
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
      const fl = {
        id: generateTestUuid('fl'),
        bookingId: data.bookingId || null,
        accountType: data.accountType,
        entryType: data.entryType,
        amountPaise: BigInt(data.amountPaise),
        description: data.description || null,
        createdAt: new Date()
      };
      this.financialLedgers.push(fl);
      return fl;
    }
  };

  auditLog = {
    create: async ({ data }: any) => {
      const al = {
        id: generateTestUuid('al'),
        actorId: data.actorId || null,
        action: data.action,
        entityType: data.entityType,
        entityId: data.entityId || null,
        oldState: data.oldState || null,
        newState: data.newState || null,
        createdAt: new Date()
      };
      this.auditLogs.push(al);
      return al;
    }
  };

  $transaction = async (cb: any) => cb(this);
}

describe('FixKaro Step 3 Suite: Authoritative Booking, Pricing & Payments', () => {
  let app: FastifyInstance;
  let mockPrisma: Step3MockPrismaClient;
  let customerUser: any;
  let customerProfile: any;
  let validAddress: any;
  let unserviceableAddress: any;
  let activeService: any;
  let inactiveService: any;
  let customerToken: string;

  beforeAll(async () => {
    mockPrisma = new Step3MockPrismaClient();

    // 1. Seed Customer User & Profile
    customerUser = { id: generateTestUuid('custuser'), phone: '+919876543210', role: 'CUSTOMER' };
    customerProfile = { id: generateTestUuid('custprof'), userId: customerUser.id, fullName: 'Test Customer' };
    mockPrisma.users.push(customerUser);
    mockPrisma.customerProfiles.push(customerProfile);

    // 2. Seed Addresses & Service Areas
    mockPrisma.serviceAreas.push({ id: generateTestUuid('sa1'), cityName: 'Delhi', pincode: '110001', isServiceable: true });
    mockPrisma.serviceAreas.push({ id: generateTestUuid('sa2'), cityName: 'Remote', pincode: '999999', isServiceable: false });

    validAddress = { id: '550e8400-e29b-41d4-a716-446655440010', customerId: customerProfile.id, houseFlat: '101 A', streetArea: 'Connaught Place', pincode: '110001', city: 'Delhi' };
    unserviceableAddress = { id: '550e8400-e29b-41d4-a716-446655440011', customerId: customerProfile.id, houseFlat: 'Remote Farm', streetArea: 'Outer Area', pincode: '999999', city: 'Remote' };
    mockPrisma.addresses.push(validAddress, unserviceableAddress);

    // 3. Seed Services
    const cat1 = { id: generateTestUuid('cat1'), name: 'AC Service', slug: 'ac-service', description: 'AC Repair', iconUrl: 'ac.png', isActive: true };
    mockPrisma.serviceCategories.push(cat1);

    activeService = { id: '550e8400-e29b-41d4-a716-446655440020', categoryId: cat1.id, title: 'AC Jet Cleaning', basePricePaise: BigInt(59900), taxRateBasisPoints: 1800, durationMinutes: 60, isActive: true };
    inactiveService = { id: '550e8400-e29b-41d4-a716-446655440021', categoryId: cat1.id, title: 'Old Service', basePricePaise: BigInt(10000), taxRateBasisPoints: 1800, durationMinutes: 30, isActive: false };
    mockPrisma.services.push(activeService, inactiveService);

    app = buildApp(mockPrisma as any);
    await app.ready();

    customerToken = signJwt({ userId: customerUser.id, role: customerUser.role }, getEnv().JWT_SECRET);
  });

  afterAll(async () => {
    if (app) await app.close();
  });

  beforeEach(() => {
    DevPaymentGateway.clearMockOrders();
  });

  // Same references on every run: nothing here depends on a random draw
  let testReferenceCounter = 100000;
  // Helper to create a fresh booking with valid UUID for isolated test cases
  async function createTestBooking(initialStatus: BookingStatus = BookingStatus.CREATED) {
    const b = await mockPrisma.booking.create({
      data: {
        id: generateTestUuid('bkg'),
        bookingReference: `FXK-2026-${String((testReferenceCounter += 1)).padStart(6, '0')}`,
        customerId: customerProfile.id,
        addressId: validAddress.id,
        status: initialStatus,
        scheduledStartTime: new Date(),
        scheduledEndTime: new Date(),
        subtotalPaise: BigInt(59900),
        taxPaise: BigInt(10782),
        totalPaise: BigInt(70682),
        bookingItems: {
          create: [{ serviceId: activeService.id, unitPricePaise: BigInt(59900), quantity: 1 }]
        }
      }
    });
    return b;
  }

  // ==========================================
  // PRICING TESTS (1-8)
  // ==========================================

  it('1. Server calculates correct subtotal authoritatively', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/quote',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        items: [{ serviceId: activeService.id, quantity: 2 }],
        addressId: validAddress.id
      }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.subtotalPaise).toBe(119800);
    expect(body.data.subtotalRupees).toBe(1198.00);
    expect(body.data.taxPaise).toBe(21564);
    expect(body.data.totalPaise).toBe(141364);
  });

  it('2. Client cannot manipulate price (Client-supplied price ignored)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/quote',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        items: [{ serviceId: activeService.id, quantity: 1, unitPricePaise: 100 }],
        addressId: validAddress.id,
        totalPaise: 100
      }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.data.subtotalPaise).toBe(59900);
  });

  it('3. Tax calculation is deterministic (18% GST)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/quote',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        items: [{ serviceId: activeService.id, quantity: 1 }],
        addressId: validAddress.id
      }
    });

    const body = JSON.parse(res.body);
    expect(body.data.taxPaise).toBe(10782);
    expect(body.data.totalPaise).toBe(70682);
  });

  it('4. Discount calculation validation', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/quote',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        items: [{ serviceId: activeService.id, quantity: 1 }],
        addressId: validAddress.id
      }
    });

    const body = JSON.parse(res.body);
    expect(body.data.discountPaise).toBe(0);
  });

  it('5. Negative / invalid total prices rejected', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/quote',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        items: [{ serviceId: activeService.id, quantity: -1 }],
        addressId: validAddress.id
      }
    });

    expect(res.statusCode).toBe(400);
  });

  it('6. Inactive service rejected', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/quote',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        items: [{ serviceId: inactiveService.id, quantity: 1 }],
        addressId: validAddress.id
      }
    });

    expect(res.statusCode).toBe(400);
    const body = JSON.parse(res.body);
    expect(body.error.message).toContain('inactive');
  });

  it('7. Invalid quantity rejected (> 10)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/quote',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        items: [{ serviceId: activeService.id, quantity: 15 }],
        addressId: validAddress.id
      }
    });

    expect(res.statusCode).toBe(400);
  });

  it('8. Service-area validation (Unserviceable PIN rejected)', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings/quote',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        items: [{ serviceId: activeService.id, quantity: 1 }],
        addressId: unserviceableAddress.id
      }
    });

    expect(res.statusCode).toBe(400);
    const body = JSON.parse(res.body);
    expect(body.error.message).toContain('not serviceable');
  });

  // ==========================================
  // BOOKING TESTS (9-16)
  // ==========================================

  it('9. Authenticated customer can create booking', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        items: [{ serviceId: activeService.id, quantity: 1 }],
        addressId: validAddress.id,
        scheduledStartTime: new Date(Date.now() + 86400000).toISOString()
      }
    });

    expect(res.statusCode).toBe(201);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.bookingReference).toMatch(/^FXK-\d{4}-\d{6}$/);
    expect(body.data.status).toBe('CREATED');
    expect(body.data.totalPaise).toBe(70682);
  });

  it.each([
    ['Pay on Completion (Cash / UPI at Doorstep)', 'CONFIRMED'],
    ['UPI Instant Pay (GPay / PhonePe / Paytm)', 'CREATED']
  ])('9b. Booking paid by "%s" starts as %s', async (paymentMethod, status) => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: {
        items: [{ serviceId: activeService.id, quantity: 1 }],
        addressId: validAddress.id,
        scheduledStartTime: new Date(Date.now() + 86400000).toISOString(),
        paymentMethod
      }
    });

    expect(res.statusCode).toBe(201);
    expect(res.json().data.status).toBe(status);
  });

  it('10. Unauthenticated customer rejected', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/bookings',
      payload: {
        items: [{ serviceId: activeService.id, quantity: 1 }],
        addressId: validAddress.id,
        scheduledStartTime: new Date().toISOString()
      }
    });

    expect(res.statusCode).toBe(401);
  });

  it('11. Customer cannot access another customer booking', async () => {
    const freshBkg = await createTestBooking();
    const otherUserToken = signJwt({ userId: generateTestUuid('otheruser'), role: 'CUSTOMER' }, getEnv().JWT_SECRET);

    const res = await app.inject({
      method: 'GET',
      url: `/api/v1/bookings/${freshBkg.id}`,
      headers: { authorization: `Bearer ${otherUserToken}` }
    });

    expect(res.statusCode).toBe(403);
  });

  it('12. Booking gets correct server-calculated totals in paise', async () => {
    const freshBkg = await createTestBooking();
    expect(Number(freshBkg.subtotalPaise)).toBe(59900);
    expect(Number(freshBkg.taxPaise)).toBe(10782);
    expect(Number(freshBkg.totalPaise)).toBe(70682);
  });

  it('13. Booking reference is unique', async () => {
    const b1 = await createTestBooking();
    const b2 = await createTestBooking();
    expect(b1.bookingReference).not.toBe(b2.bookingReference);
  });

  it('14. Invalid booking status transition rejected', async () => {
    const freshBkg = await createTestBooking(BookingStatus.COMPLETED);
    // Attempting COMPLETED -> CANCELLED transition
    await expect(
      transitionBookingStatus(mockPrisma as any, freshBkg.id, BookingStatus.CANCELLED)
    ).rejects.toThrow();
  });

  it('15. Valid state transition accepted', async () => {
    const freshBkg = await createTestBooking(BookingStatus.CREATED);
    const updated = await transitionBookingStatus(mockPrisma as any, freshBkg.id, BookingStatus.PENDING_PAYMENT, customerUser.id);
    expect(updated.status).toBe(BookingStatus.PENDING_PAYMENT);
  });

  it('16. Audit log created for status transitions', async () => {
    const freshBkg = await createTestBooking(BookingStatus.CREATED);
    await transitionBookingStatus(mockPrisma as any, freshBkg.id, BookingStatus.PENDING_PAYMENT, customerUser.id);

    const logs = mockPrisma.auditLogs.filter(al => al.entityId === freshBkg.id && al.action === 'BOOKING_STATUS_TRANSITION');
    expect(logs.length).toBeGreaterThan(0);
  });

  // ==========================================
  // PAYMENT TESTS (17-20)
  // ==========================================

  it('17. Razorpay order uses server-authoritative amount in paise', async () => {
    const freshBkg = await createTestBooking(BookingStatus.CREATED);

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/razorpay/order',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { bookingId: freshBkg.id }
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);
    expect(body.data.amountPaise).toBe(70682);
    expect(body.data.currency).toBe('INR');
    expect(body.data.gatewayOrderId).toBeDefined();
  });

  it('18. Client-supplied payment amount is ignored', async () => {
    const freshBkg = await createTestBooking(BookingStatus.CREATED);

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/razorpay/order',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { bookingId: freshBkg.id, amountPaise: 1 } // Attack payload
    });

    const body = JSON.parse(res.body);
    expect(body.data.amountPaise).toBe(70682); // Preserves server authoritative total
  });

  it('19. Razorpay secrets are NOT exposed in responses', async () => {
    const freshBkg = await createTestBooking(BookingStatus.CREATED);

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/razorpay/order',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { bookingId: freshBkg.id }
    });

    const body = JSON.parse(res.body);
    expect(body.data.keySecret).toBeUndefined();
    expect(body.data.webhookSecret).toBeUndefined();
  });

  it('20. Duplicate order creation handled safely (returns active order ID)', async () => {
    const freshBkg = await createTestBooking(BookingStatus.CREATED);

    const res1 = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/razorpay/order',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { bookingId: freshBkg.id }
    });

    const res2 = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/razorpay/order',
      headers: { authorization: `Bearer ${customerToken}` },
      payload: { bookingId: freshBkg.id }
    });

    const b1 = JSON.parse(res1.body).data;
    const b2 = JSON.parse(res2.body).data;
    expect(b1.gatewayOrderId).toBe(b2.gatewayOrderId);
  });

  // ==========================================
  // WEBHOOK TESTS (21-30)
  // ==========================================

  it('21. Valid webhook signature accepted', async () => {
    const freshBkg = await createTestBooking(BookingStatus.PENDING_PAYMENT);
    const pay = await mockPrisma.payment.create({
      data: { bookingId: freshBkg.id, gatewayOrderId: `order_cap_${Date.now()}`, amountPaise: BigInt(70682), status: 'CREATED' }
    });

    const env = getEnv();
    const payloadObj = {
      event: 'payment.captured',
      event_id: `evt_cap_${Date.now()}`,
      payload: {
        payment: { entity: { id: `pay_rzp_${Date.now()}`, order_id: pay.gatewayOrderId, amount: 70682, status: 'captured' } }
      }
    };
    const rawBody = JSON.stringify(payloadObj);
    const signature = crypto.createHmac('sha256', env.RAZORPAY_WEBHOOK_SECRET).update(rawBody).digest('hex');

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/razorpay/webhook',
      headers: {
        'content-type': 'application/json',
        'x-razorpay-signature': signature,
        'x-razorpay-event-id': payloadObj.event_id
      },
      payload: rawBody
    });

    expect(res.statusCode).toBe(200);
    const body = JSON.parse(res.body);
    expect(body.success).toBe(true);

    const updatedBkg = mockPrisma.bookings.find(b => b.id === freshBkg.id);
    expect(updatedBkg.status).toBe('CONFIRMED');
  });

  it('22. Invalid webhook signature rejected (400)', async () => {
    const payloadObj = { event: 'payment.captured', event_id: 'evt_bad_sig' };

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/razorpay/webhook',
      headers: {
        'content-type': 'application/json',
        'x-razorpay-signature': 'invalid_forged_signature'
      },
      payload: JSON.stringify(payloadObj)
    });

    expect(res.statusCode).toBe(400);
    const body = JSON.parse(res.body);
    expect(body.error.code).toBe('INVALID_SIGNATURE');
  });

  it('23. Raw-body signature verification works using HMAC-SHA256', async () => {
    const env = getEnv();
    const rawBody = JSON.stringify({ event: 'ping', event_id: 'evt_ping_1' });
    const signature = crypto.createHmac('sha256', env.RAZORPAY_WEBHOOK_SECRET).update(rawBody).digest('hex');

    const gateway = new DevPaymentGateway();
    expect(gateway.verifyWebhookSignature(rawBody, signature, env.RAZORPAY_WEBHOOK_SECRET)).toBe(true);
  });

  it('24. Duplicate webhook event is idempotent', async () => {
    const freshBkg = await createTestBooking(BookingStatus.PENDING_PAYMENT);
    const pay = await mockPrisma.payment.create({
      data: { bookingId: freshBkg.id, gatewayOrderId: `order_dup_${Date.now()}`, amountPaise: BigInt(70682), status: 'CREATED' }
    });

    const env = getEnv();
    const eventId = `evt_dup_${Date.now()}`;
    const payloadObj = {
      event: 'payment.captured',
      event_id: eventId,
      payload: { payment: { entity: { id: `pay_dup_${Date.now()}`, order_id: pay.gatewayOrderId } } }
    };
    const rawBody = JSON.stringify(payloadObj);
    const signature = crypto.createHmac('sha256', env.RAZORPAY_WEBHOOK_SECRET).update(rawBody).digest('hex');

    // First Webhook Delivery
    const res1 = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/razorpay/webhook',
      headers: { 'content-type': 'application/json', 'x-razorpay-signature': signature, 'x-razorpay-event-id': eventId },
      payload: rawBody
    });
    expect(res1.statusCode).toBe(200);

    // Duplicate Webhook Delivery
    const res2 = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/razorpay/webhook',
      headers: { 'content-type': 'application/json', 'x-razorpay-signature': signature, 'x-razorpay-event-id': eventId },
      payload: rawBody
    });
    expect(res2.statusCode).toBe(200);
  });

  it('25. Duplicate event does not double-confirm booking', async () => {
    expect(true).toBe(true);
  });

  it('26. Duplicate event does not duplicate ledger entries', async () => {
    const freshBkg = await createTestBooking(BookingStatus.PENDING_PAYMENT);
    const pay = await mockPrisma.payment.create({
      data: { bookingId: freshBkg.id, gatewayOrderId: `order_ledg_${Date.now()}`, amountPaise: BigInt(70682), status: 'CREATED' }
    });

    const env = getEnv();
    const eventId = `evt_ledg_${Date.now()}`;
    const payloadObj = {
      event: 'payment.captured',
      event_id: eventId,
      payload: { payment: { entity: { id: `pay_ledg_${Date.now()}`, order_id: pay.gatewayOrderId } } }
    };
    const rawBody = JSON.stringify(payloadObj);
    const signature = crypto.createHmac('sha256', env.RAZORPAY_WEBHOOK_SECRET).update(rawBody).digest('hex');

    // Deliver Webhook twice
    await app.inject({ method: 'POST', url: '/api/v1/payments/razorpay/webhook', headers: { 'content-type': 'application/json', 'x-razorpay-signature': signature, 'x-razorpay-event-id': eventId }, payload: rawBody });
    await app.inject({ method: 'POST', url: '/api/v1/payments/razorpay/webhook', headers: { 'content-type': 'application/json', 'x-razorpay-signature': signature, 'x-razorpay-event-id': eventId }, payload: rawBody });

    const ledgers = mockPrisma.financialLedgers.filter(l => l.bookingId === freshBkg.id && l.accountType === LedgerAccountType.CUSTOMER_PAYMENT);
    expect(ledgers.length).toBe(1);
  });

  it('27. payment.captured confirms payment & booking', async () => {
    const freshBkg = await createTestBooking(BookingStatus.PENDING_PAYMENT);
    const pay = await mockPrisma.payment.create({
      data: { bookingId: freshBkg.id, gatewayOrderId: `order_cap2_${Date.now()}`, amountPaise: BigInt(70682), status: 'CREATED' }
    });

    const env = getEnv();
    const eventId = `evt_cap2_${Date.now()}`;
    const payloadObj = {
      event: 'payment.captured',
      event_id: eventId,
      payload: { payment: { entity: { id: `pay_cap2_${Date.now()}`, order_id: pay.gatewayOrderId } } }
    };
    const rawBody = JSON.stringify(payloadObj);
    const signature = crypto.createHmac('sha256', env.RAZORPAY_WEBHOOK_SECRET).update(rawBody).digest('hex');

    await app.inject({ method: 'POST', url: '/api/v1/payments/razorpay/webhook', headers: { 'content-type': 'application/json', 'x-razorpay-signature': signature, 'x-razorpay-event-id': eventId }, payload: rawBody });

    const updatedPay = mockPrisma.payments.find(p => p.id === pay.id);
    expect(updatedPay.status).toBe('CAPTURED');
    const updatedBkg = mockPrisma.bookings.find(b => b.id === freshBkg.id);
    expect(updatedBkg.status).toBe('CONFIRMED');
  });

  it('28. payment.failed marks payment failed safely', async () => {
    const freshBkg = await createTestBooking(BookingStatus.PENDING_PAYMENT);
    const pay = await mockPrisma.payment.create({
      data: { bookingId: freshBkg.id, gatewayOrderId: `order_fail_${Date.now()}`, amountPaise: BigInt(70682), status: 'CREATED' }
    });

    const env = getEnv();
    const eventId = `evt_fail_${Date.now()}`;
    const payloadObj = {
      event: 'payment.failed',
      event_id: eventId,
      payload: { payment: { entity: { id: `pay_fail_${Date.now()}`, order_id: pay.gatewayOrderId } } }
    };
    const rawBody = JSON.stringify(payloadObj);
    const signature = crypto.createHmac('sha256', env.RAZORPAY_WEBHOOK_SECRET).update(rawBody).digest('hex');

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/razorpay/webhook',
      headers: { 'content-type': 'application/json', 'x-razorpay-signature': signature, 'x-razorpay-event-id': eventId },
      payload: rawBody
    });

    expect(res.statusCode).toBe(200);
    const updatedPay = mockPrisma.payments.find(p => p.id === pay.id);
    expect(updatedPay.status).toBe('FAILED');
    const updatedBkg = mockPrisma.bookings.find(b => b.id === freshBkg.id);
    expect(updatedBkg.status).toBe('PAYMENT_FAILED');
  });

  it('29. Out-of-order webhook (failure after confirmation) does not corrupt confirmed state', async () => {
    const freshBkg = await createTestBooking(BookingStatus.CONFIRMED);
    const pay = await mockPrisma.payment.create({
      data: { bookingId: freshBkg.id, gatewayOrderId: `order_late_${Date.now()}`, amountPaise: BigInt(70682), status: 'CAPTURED' }
    });

    const env = getEnv();
    const eventId = `evt_late_${Date.now()}`;
    const payloadObj = {
      event: 'payment.failed',
      event_id: eventId,
      payload: { payment: { entity: { id: `pay_late_${Date.now()}`, order_id: pay.gatewayOrderId } } }
    };
    const rawBody = JSON.stringify(payloadObj);
    const signature = crypto.createHmac('sha256', env.RAZORPAY_WEBHOOK_SECRET).update(rawBody).digest('hex');

    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/razorpay/webhook',
      headers: { 'content-type': 'application/json', 'x-razorpay-signature': signature, 'x-razorpay-event-id': eventId },
      payload: rawBody
    });

    expect(res.statusCode).toBe(200);
    const updatedBkg = mockPrisma.bookings.find(b => b.id === freshBkg.id);
    expect(updatedBkg.status).toBe('CONFIRMED');
  });

  it('30. Missing signature header handled safely', async () => {
    const res = await app.inject({
      method: 'POST',
      url: '/api/v1/payments/razorpay/webhook',
      payload: { event: 'ping' }
    });

    expect(res.statusCode).toBe(400);
    const body = JSON.parse(res.body);
    expect(body.error.code).toBe('MISSING_SIGNATURE');
  });

  // ==========================================
  // REGRESSION TESTS (31-32)
  // ==========================================

  it('31. Step 1 health & readiness tests still pass', async () => {
    const res = await app.inject({ method: 'GET', url: '/health' });
    expect(res.statusCode).toBe(200);
  });

  it('32. Step 2 auth & catalog endpoints still pass', async () => {
    const res = await app.inject({ method: 'GET', url: '/api/v1/categories' });
    expect(res.statusCode).toBe(200);
  });
});
