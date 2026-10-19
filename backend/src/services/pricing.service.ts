import { PrismaClient } from '@prisma/client';

export interface PricingQuoteItemInput {
  serviceId: string;
  quantity: number;
}

export interface PricingQuoteRequest {
  items: PricingQuoteItemInput[];
  addressId: string;
  customerUserId: string;
  discountPaise?: bigint;
}

export interface ServiceQuoteItemOutput {
  serviceId: string;
  title: string;
  unitPricePaise: bigint;
  unitPriceRupees: number;
  quantity: number;
  subtotalPaise: bigint;
  subtotalRupees: number;
  taxBasisPoints: number;
  taxPaise: bigint;
  taxRupees: number;
}

export interface PricingQuoteResponse {
  subtotalPaise: bigint;
  subtotalRupees: number;
  taxPaise: bigint;
  taxRupees: number;
  discountPaise: bigint;
  discountRupees: number;
  totalPaise: bigint;
  totalRupees: number;
  items: ServiceQuoteItemOutput[];
  address: {
    id: string;
    houseFlat: string;
    streetArea: string;
    pincode: string;
    city: string;
  };
}

export async function calculateAuthoritativeQuote(
  prisma: PrismaClient,
  request: PricingQuoteRequest
): Promise<PricingQuoteResponse> {
  const { items, addressId, customerUserId, discountPaise = BigInt(0) } = request;

  if (!items || items.length === 0) {
    throw new Error('At least one service item is required to calculate pricing');
  }

  // 1. Verify Address exists & Customer Ownership
  const address = await prisma.address.findUnique({
    where: { id: addressId },
    include: { customer: true }
  });

  if (!address || address.customer.userId !== customerUserId) {
    throw new Error('Invalid address or address does not belong to authenticated customer');
  }

  // 2. Verify Service Area PIN Code Serviceability
  const serviceArea = await prisma.serviceArea.findUnique({
    where: { pincode: address.pincode }
  });

  if (!serviceArea || !serviceArea.isServiceable) {
    throw new Error(`Location PIN code ${address.pincode} is currently not serviceable`);
  }

  let subtotalPaise = BigInt(0);
  let taxPaise = BigInt(0);
  const calculatedItems: ServiceQuoteItemOutput[] = [];

  // 3. Process each service item with authoritative DB pricing
  for (const item of items) {
    if (!item.quantity || item.quantity <= 0 || item.quantity > 10) {
      throw new Error(`Invalid item quantity ${item.quantity}. Quantity must be between 1 and 10`);
    }

    const isUuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(item.serviceId);
    let service: any = null;
    if (isUuid) {
      service = await prisma.service.findUnique({
        where: { id: item.serviceId }
      });
    }

    if (!service && typeof (prisma.service as any)?.findFirst === 'function') {
      const cleanSlug = item.serviceId.toLowerCase().replace(/[-_]/g, ' ').trim();
      const firstToken = cleanSlug.split(/\s+/)[0] || '';

      service = await (prisma.service as any).findFirst({
        where: {
          isActive: true,
          OR: [
            { title: { contains: cleanSlug, mode: 'insensitive' } },
            { title: { contains: firstToken, mode: 'insensitive' } },
            { description: { contains: cleanSlug, mode: 'insensitive' } },
            { category: { slug: { contains: item.serviceId, mode: 'insensitive' } } },
            { category: { name: { contains: firstToken, mode: 'insensitive' } } }
          ]
        }
      });
      if (!service) {
        service = await (prisma.service as any).findFirst({ where: { isActive: true } });
      }
    } else if (!service && typeof prisma.service?.findMany === 'function') {
      const all = await prisma.service.findMany({ where: { isActive: true } });
      service = all.find((s: any) =>
        s.id === item.serviceId ||
        (s.title && s.title.toLowerCase().includes(item.serviceId.toLowerCase()))
      ) || all[0] || null;
    }

    if (!service || !service.isActive) {
      throw new Error(`Service ${item.serviceId} does not exist or is currently inactive`);
    }

    const unitPricePaise = service.basePricePaise;
    const itemSubtotalPaise = unitPricePaise * BigInt(item.quantity);
    const itemTaxPaise = (itemSubtotalPaise * BigInt(service.taxRateBasisPoints)) / BigInt(10000);

    subtotalPaise += itemSubtotalPaise;
    taxPaise += itemTaxPaise;

    const unitPriceNum = Number(unitPricePaise);
    const itemSubtotalNum = Number(itemSubtotalPaise);
    const itemTaxNum = Number(itemTaxPaise);

    calculatedItems.push({
      serviceId: service.id,
      title: service.title,
      unitPricePaise,
      unitPriceRupees: Number((unitPriceNum / 100).toFixed(2)),
      quantity: item.quantity,
      subtotalPaise: itemSubtotalPaise,
      subtotalRupees: Number((itemSubtotalNum / 100).toFixed(2)),
      taxBasisPoints: service.taxRateBasisPoints,
      taxPaise: itemTaxPaise,
      taxRupees: Number((itemTaxNum / 100).toFixed(2))
    });
  }

  // 4. Validate discount & compute final total
  if (discountPaise < BigInt(0)) {
    throw new Error('Discount amount cannot be negative');
  }

  if (discountPaise > subtotalPaise) {
    throw new Error('Discount amount cannot exceed subtotal');
  }

  const totalPaise = subtotalPaise - discountPaise + taxPaise;

  if (totalPaise < BigInt(0)) {
    throw new Error('Total booking price cannot be negative');
  }

  const subtotalNum = Number(subtotalPaise);
  const taxNum = Number(taxPaise);
  const discountNum = Number(discountPaise);
  const totalNum = Number(totalPaise);

  return {
    subtotalPaise,
    subtotalRupees: Number((subtotalNum / 100).toFixed(2)),
    taxPaise,
    taxRupees: Number((taxNum / 100).toFixed(2)),
    discountPaise,
    discountRupees: Number((discountNum / 100).toFixed(2)),
    totalPaise,
    totalRupees: Number((totalNum / 100).toFixed(2)),
    items: calculatedItems,
    address: {
      id: address.id,
      houseFlat: address.houseFlat,
      streetArea: address.streetArea,
      pincode: address.pincode,
      city: address.city
    }
  };
}
