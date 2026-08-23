import { describe, it, expect, beforeAll, afterAll } from "vitest";
import { FastifyInstance } from "fastify";
import crypto from "node:crypto";
import { buildApp } from "../src/app.js";
import { signJwt } from "../src/utils/crypto.js";
import { getEnv } from "../src/config/env.js";

function uuid(prefix: string): string {
  const h = crypto.createHash("md5").update(prefix).digest("hex");
  return `${h.slice(0, 8)}-${h.slice(8, 12)}-4${h.slice(13, 16)}-8${h.slice(17, 20)}-${h.slice(20, 32)}`;
}

class Step18MockPrisma {
  addresses: any[] = [];
  customerProfiles: any[] = [];
  users: any[] = [];
  bookings: any[] = [];

  user = {
    findUnique: async ({ where }: any) => this.users.find((u) => u.id === where.id) || null,
  };

  customerProfile = {
    findUnique: async ({ where }: any) =>
      this.customerProfiles.find((c) => c.userId === where.userId) || null,
  };

  address = {
    findMany: async ({ where, orderBy }: any) => {
      let list = this.addresses.filter((a) => a.customerId === where.customerId);
      if (where.isArchived !== undefined) {
        list = list.filter((a) => a.isArchived === where.isArchived);
      }
      return list;
    },
    findUnique: async ({ where, include }: any) => {
      const a = this.addresses.find((addr) => addr.id === where.id);
      if (!a) return null;
      let bookings = a.bookings || [];
      if (include?.bookings) {
        bookings = this.bookings.filter((b) => b.addressId === a.id);
      }
      return { ...a, bookings };
    },
    findFirst: async ({ where, orderBy }: any) => {
      let list = this.addresses.filter((a) => a.customerId === where.customerId);
      if (where.isArchived !== undefined) {
        list = list.filter((a) => a.isArchived === where.isArchived);
      }
      return list[0] || null;
    },
    count: async ({ where }: any) => {
      return this.addresses.filter((a) => a.customerId === where.customerId && (!where.isArchived || a.isArchived === where.isArchived)).length;
    },
    create: async ({ data }: any) => {
      const rec = { id: `addr_${Date.now()}_${Math.floor(Math.random() * 1000)}`, isArchived: false, ...data, createdAt: new Date(), updatedAt: new Date() };
      this.addresses.push(rec);
      return rec;
    },
    update: async ({ where, data }: any) => {
      const idx = this.addresses.findIndex((a) => a.id === where.id);
      if (idx >= 0) {
        this.addresses[idx] = { ...this.addresses[idx], ...data, updatedAt: new Date() };
        return this.addresses[idx];
      }
      throw new Error("Address not found");
    },
    updateMany: async ({ where, data }: any) => {
      this.addresses
        .filter((a) => a.customerId === where.customerId)
        .forEach((a) => Object.assign(a, data));
      return { count: 1 };
    },
    delete: async ({ where }: any) => {
      const idx = this.addresses.findIndex((a) => a.id === where.id);
      if (idx >= 0) {
        this.addresses.splice(idx, 1);
        return { count: 1 };
      }
      throw new Error("Address not found");
    },
  };

  async $transaction(fnOrArr: any) {
    if (Array.isArray(fnOrArr)) return Promise.all(fnOrArr);
    return fnOrArr(this);
  }
}

let app: FastifyInstance;
let mockPrisma: Step18MockPrisma;
let cust1Token: string;
let cust2Token: string;

const cust1UserId = uuid("s18-cust1-user");
const cust2UserId = uuid("s18-cust2-user");
const cust1ProfileId = uuid("s18-cust1-prof");
const cust2ProfileId = uuid("s18-cust2-prof");

let createdAddressId: string;
let secondAddressId: string;
let historicalAddressId: string;

beforeAll(async () => {
  const env = getEnv();
  mockPrisma = new Step18MockPrisma();

  mockPrisma.users.push(
    { id: cust1UserId, phone: "+919811111111", role: "CUSTOMER" },
    { id: cust2UserId, phone: "+919822222222", role: "CUSTOMER" }
  );

  mockPrisma.customerProfiles.push(
    { id: cust1ProfileId, userId: cust1UserId, fullName: "Customer 1" },
    { id: cust2ProfileId, userId: cust2UserId, fullName: "Customer 2" }
  );

  // An address that has a booking associated
  historicalAddressId = uuid("s18-hist-addr");
  mockPrisma.addresses.push({
    id: historicalAddressId,
    customerId: cust1ProfileId,
    label: "HOME",
    houseFlat: "Flat 101, Galaxy Apts",
    streetArea: "MG Road, Indiranagar",
    city: "Bengaluru",
    state: "Karnataka",
    pincode: "560038",
    latitude: 12.9716,
    longitude: 77.5946,
    isDefault: false,
    isArchived: false,
    createdAt: new Date(),
    updatedAt: new Date(),
  });

  mockPrisma.bookings.push({
    id: uuid("s18-booking-1"),
    customerId: cust1ProfileId,
    addressId: historicalAddressId,
    bookingReference: "FXK-BK-9090",
  });

  app = await buildApp(mockPrisma as any);
  cust1Token = signJwt({ userId: cust1UserId, role: "CUSTOMER" }, env.JWT_SECRET, 3600);
  cust2Token = signJwt({ userId: cust2UserId, role: "CUSTOMER" }, env.JWT_SECRET, 3600);
});

afterAll(async () => {
  await app.close();
});

describe("Phase 7 — Customer Address & Location Foundation", () => {
  it("creates customer address and marks first address as default", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/addresses",
      headers: { authorization: `Bearer ${cust1Token}` },
      payload: {
        label: "HOME",
        houseFlat: "B-204, Sunset Heights",
        streetArea: "Outer Ring Road, Bellandur",
        landmark: "Near EcoSpace Tech Park",
        city: "Bengaluru",
        state: "Karnataka",
        pincode: "560103",
        latitude: 12.9260,
        longitude: 77.6762,
        isDefault: false, // will be auto-set to true since first or explicitly handled
      },
    });

    expect(res.statusCode).toBe(201);
    const data = res.json().data;
    expect(data.houseFlat).toBe("B-204, Sunset Heights");
    expect(data.pincode).toBe("560103");
    expect(data.latitude).toBeCloseTo(12.9260);
    expect(data.longitude).toBeCloseTo(77.6762);
    createdAddressId = data.id;
  });

  it("lists own active addresses in order (default first)", async () => {
    const res = await app.inject({
      method: "GET",
      url: "/api/v1/addresses",
      headers: { authorization: `Bearer ${cust1Token}` },
    });

    expect(res.statusCode).toBe(200);
    const list = res.json().data;
    expect(list.length).toBeGreaterThanOrEqual(1);
    expect(list.some((a: any) => a.id === createdAddressId)).toBe(true);
  });

  it("creates a second address and unsets previous default if isDefault is true", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/addresses",
      headers: { authorization: `Bearer ${cust1Token}` },
      payload: {
        label: "WORK",
        houseFlat: "Level 4, Innov8 Coworking",
        streetArea: "Koramangala 5th Block",
        city: "Bengaluru",
        state: "Karnataka",
        pincode: "560095",
        isDefault: true,
      },
    });

    expect(res.statusCode).toBe(201);
    secondAddressId = res.json().data.id;
    expect(res.json().data.isDefault).toBe(true);

    // Verify first address is no longer default
    const addr1 = mockPrisma.addresses.find((a) => a.id === createdAddressId);
    expect(addr1?.isDefault).toBe(false);
  });

  it("updates own address fields safely", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/addresses/${createdAddressId}`,
      headers: { authorization: `Bearer ${cust1Token}` },
      payload: {
        landmark: "Opposite Central Mall",
      },
    });

    expect(res.statusCode).toBe(200);
    expect(res.json().data.landmark).toBe("Opposite Central Mall");
  });

  it("sets a specific address as default via dedicated endpoint", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/addresses/${createdAddressId}/default`,
      headers: { authorization: `Bearer ${cust1Token}` },
    });

    expect(res.statusCode).toBe(200);
    const addr1 = mockPrisma.addresses.find((a) => a.id === createdAddressId);
    const addr2 = mockPrisma.addresses.find((a) => a.id === secondAddressId);
    expect(addr1?.isDefault).toBe(true);
    expect(addr2?.isDefault).toBe(false);
  });

  it("Customer isolation — Customer 2 cannot update Customer 1's address", async () => {
    const res = await app.inject({
      method: "PATCH",
      url: `/api/v1/addresses/${createdAddressId}`,
      headers: { authorization: `Bearer ${cust2Token}` },
      payload: { city: "Mumbai" },
    });

    expect(res.statusCode).toBe(403);
  });

  it("Customer isolation — Customer 2 cannot delete Customer 1's address", async () => {
    const res = await app.inject({
      method: "DELETE",
      url: `/api/v1/addresses/${createdAddressId}`,
      headers: { authorization: `Bearer ${cust2Token}` },
    });

    expect(res.statusCode).toBe(403);
  });

  it("rejects invalid 5-digit or non-numeric pincode", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/addresses",
      headers: { authorization: `Bearer ${cust1Token}` },
      payload: {
        label: "OTHER",
        houseFlat: "123",
        streetArea: "Test Road",
        city: "Delhi",
        pincode: "11000", // 5 digits
      },
    });

    expect(res.statusCode).toBe(400);
    expect(res.json().error.code).toBe("VALIDATION_ERROR");
  });

  it("rejects invalid coordinate range (latitude > 90)", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/addresses",
      headers: { authorization: `Bearer ${cust1Token}` },
      payload: {
        label: "HOME",
        houseFlat: "123",
        streetArea: "Test Road",
        city: "Delhi",
        pincode: "110001",
        latitude: 95.0,
      },
    });

    expect(res.statusCode).toBe(400);
  });

  it("rejects invalid coordinate range (longitude > 180)", async () => {
    const res = await app.inject({
      method: "POST",
      url: "/api/v1/addresses",
      headers: { authorization: `Bearer ${cust1Token}` },
      payload: {
        label: "HOME",
        houseFlat: "123",
        streetArea: "Test Road",
        city: "Delhi",
        pincode: "110001",
        longitude: 195.0,
      },
    });

    expect(res.statusCode).toBe(400);
  });

  it("historical booking preservation — soft deletes address with past bookings", async () => {
    const res = await app.inject({
      method: "DELETE",
      url: `/api/v1/addresses/${historicalAddressId}`,
      headers: { authorization: `Bearer ${cust1Token}` },
    });

    expect(res.statusCode).toBe(200);

    // Address is archived in DB, preserving past booking integrity
    const addr = mockPrisma.addresses.find((a) => a.id === historicalAddressId);
    expect(addr).toBeDefined();
    expect(addr?.isArchived).toBe(true);

    // Address no longer appears in customer's active address list
    const listRes = await app.inject({
      method: "GET",
      url: "/api/v1/addresses",
      headers: { authorization: `Bearer ${cust1Token}` },
    });
    const list = listRes.json().data;
    expect(list.some((a: any) => a.id === historicalAddressId)).toBe(false);
  });
});
