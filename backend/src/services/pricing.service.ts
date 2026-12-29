import { gstBasisPoints } from '../config/pilot-settings.js';
import { PrismaClient } from '@prisma/client';
import { getPlatformControls } from './platform-control.service.js';
import { checkOperationalGate } from './feature-flag.service.js';
import { isAreaBookable } from './location-distance.service.js';

export interface PricingQuoteItemInput {
  serviceId: string;
  quantity: number;
}

export interface PricingQuoteRequest {
  items: PricingQuoteItemInput[];
  addressId: string;
  customerUserId: string;
  discountPaise?: bigint;
  /** Express priority surcharge — fee amount is always computed server-side; do not trust client total. */
  isExpress?: boolean;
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

/** Server-authoritative express priority surcharge: ₹100 flat (10000 paise). Never read from client payload. */
export const EXPRESS_FEE_PAISE = BigInt(10000);

export interface PricingQuoteResponse {
  subtotalPaise: bigint;
  subtotalRupees: number;
  taxPaise: bigint;
  taxRupees: number;
  discountPaise: bigint;
  discountRupees: number;
  /** Express priority surcharge — always 0 if isExpress false; always EXPRESS_FEE_PAISE if true. */
  expressFeePaise: bigint;
  expressFeePaiseRupees: number;
  totalPaise: bigint;
  totalRupees: number;
  isExpress: boolean;
  items: ServiceQuoteItemOutput[];
  address: {
    id: string;
    houseFlat: string;
    streetArea: string;
    pincode: string;
    city: string;
    isExpressSupported: boolean;
  };
}

export async function calculateAuthoritativeQuote(
  prisma: PrismaClient,
  request: PricingQuoteRequest
): Promise<PricingQuoteResponse> {
  const { items, addressId, customerUserId, discountPaise = BigInt(0), isExpress = false } = request;

  if (!items || items.length === 0) {
    throw new Error('At least one service item is required to calculate pricing');
  }

  // 1. Verify Address exists & Customer Ownership
  const address = await prisma.address.findUnique({
    where: { id: addressId },
    include: { customer: true }
  });

  if (!address || !address.customer || address.customer.userId !== customerUserId) {
    throw new Error('Invalid address or address does not belong to authenticated customer');
  }

  // 2. Verify Service Area PIN Code Serviceability
  const serviceArea = await prisma.serviceArea.findUnique({
    where: { pincode: address.pincode }
  });

  if (!serviceArea || !isAreaBookable(serviceArea)) {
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
          OR: [
            { id: item.serviceId },
            { title: { equals: item.serviceId, mode: 'insensitive' } },
            { title: { contains: cleanSlug, mode: 'insensitive' } },
            { title: { contains: firstToken, mode: 'insensitive' } }
          ]
        }
      });
    } else if (!service && typeof prisma.service?.findMany === 'function') {
      const all = await prisma.service.findMany();
      service = all.find((s: any) =>
        s.id === item.serviceId ||
        (s.title && s.title.toLowerCase().trim() === item.serviceId.toLowerCase().trim())
      ) || null;
    }

    if (!service || !service.isActive) {
      throw new Error(`Service ${service?.title || item.serviceId} does not exist or is currently inactive`);
    }

    // Authoritative Area Price Override (Area override > base price)
    let unitPricePaise = service.basePricePaise;
    if ((prisma as any).areaServicePrice) {
      try {
        const areaPrice = await (prisma as any).areaServicePrice.findFirst({
          where: {
            serviceId: service.id,
            pincode: address.pincode
          }
        });
        if (areaPrice) {
          if (areaPrice.isAvailable === false) {
            throw new Error(`Service "${service.title}" is not available in PIN code ${address.pincode}`);
          }
          if (areaPrice.customPricePaise !== null && areaPrice.customPricePaise !== undefined) {
            unitPricePaise = BigInt(areaPrice.customPricePaise);
          }
        }
      } catch (err: any) {
        if (err.message && err.message.includes('not available in PIN code')) {
          throw err;
        }
      }
    }

    const itemSubtotalPaise = unitPricePaise * BigInt(item.quantity);
    // One rate for every service, from pilot_config.json
    const taxBasisPoints = gstBasisPoints();
    const itemTaxPaise = (itemSubtotalPaise * BigInt(taxBasisPoints)) / BigInt(10000);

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
      taxBasisPoints,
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

  // 5. Server-authoritative Express fee — client cannot supply this amount.
  //    Derived dynamically from PlatformControlConfig, or 0 if disabled/killswitch active.
  //    Also gated by zone-level isExpressSupported flag on the ServiceArea record.
  let expressFeePaise = BigInt(0);
  let isExpressEffective = false;
  if (isExpress) {
    if (!serviceArea.isExpressSupported) {
      throw new Error('EXPRESS_NOT_SUPPORTED: Express service is not available in your area.');
    }
    const expressGate = await checkOperationalGate(prisma, 'EXPRESS_FEE');
    if (expressGate.allowed) {
      const controls = await getPlatformControls(prisma);
      expressFeePaise = BigInt(controls.expressFeePaise ?? EXPRESS_FEE_PAISE);
      isExpressEffective = true;
    }
  }

  const totalPaise = subtotalPaise - discountPaise + taxPaise + expressFeePaise;

  if (totalPaise < BigInt(0)) {
    throw new Error('Total booking price cannot be negative');
  }

  const subtotalNum = Number(subtotalPaise);
  const taxNum = Number(taxPaise);
  const discountNum = Number(discountPaise);
  const expressNum = Number(expressFeePaise);
  const totalNum = Number(totalPaise);

  return {
    subtotalPaise,
    subtotalRupees: Number((subtotalNum / 100).toFixed(2)),
    taxPaise,
    taxRupees: Number((taxNum / 100).toFixed(2)),
    discountPaise,
    discountRupees: Number((discountNum / 100).toFixed(2)),
    expressFeePaise,
    expressFeePaiseRupees: Number((expressNum / 100).toFixed(2)),
    totalPaise,
    totalRupees: Number((totalNum / 100).toFixed(2)),
    isExpress: isExpressEffective,
    items: calculatedItems,
    address: {
      id: address.id,
      houseFlat: address.houseFlat,
      streetArea: address.streetArea,
      pincode: address.pincode,
      city: address.city,
      isExpressSupported: (serviceArea as any).isExpressSupported === true
    }
  };
}

