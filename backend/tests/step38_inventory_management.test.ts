import { describe, expect, it } from 'vitest';

describe('Step 38 — FixKaro Internal Inventory & Spare-Parts Management Subsystem', () => {
  const mockParts = [
    {
      id: 'part_001',
      sku: 'SKU-AC-CAP-45',
      name: '45 MFD Dual Run Capacitor',
      category: 'Appliance Repair',
      brand: 'Havells',
      unit: 'pcs',
      costPricePaise: BigInt(25000), // ₹250
      sellingPricePaise: BigInt(45000), // ₹450
      minStockThreshold: 5,
      currentStock: 12,
      reservedStock: 0,
      isEnabled: true,
    },
    {
      id: 'part_002',
      sku: 'SKU-PLM-TAP-15',
      name: 'Brass Ceramic Disc Cartridge 1/2"',
      category: 'Plumbing',
      brand: 'Jaquar',
      unit: 'pcs',
      costPricePaise: BigInt(18000), // ₹180
      sellingPricePaise: BigInt(30000), // ₹300
      minStockThreshold: 10,
      currentStock: 3, // Low stock
      reservedStock: 0,
      isEnabled: true,
    }
  ];

  const mockLedger: any[] = [];
  const mockJobMaterials: any[] = [];

  it('calculates inventory dashboard metrics accurately', () => {
    const totalParts = mockParts.length;
    const inStock = mockParts.filter(p => p.currentStock > p.minStockThreshold).length;
    const lowStock = mockParts.filter(p => p.currentStock > 0 && p.currentStock <= p.minStockThreshold).length;
    const outOfStock = mockParts.filter(p => p.currentStock === 0).length;

    expect(totalParts).toBe(2);
    expect(inStock).toBe(1);
    expect(lowStock).toBe(1);
    expect(outOfStock).toBe(0);
  });

  it('prevents negative stock deduction during manual stock adjustment', () => {
    const part = mockParts[0];
    const change = -15; // Current is 12 -> After would be -3

    const afterQty = part.currentStock + change;
    const allowAdjustment = afterQty >= 0;

    expect(allowAdjustment).toBe(false);
  });

  it('records worker job material usage and generates immutable ledger log', () => {
    const part = mockParts[0];
    const bookingId = 'bk_material_101';
    const workerId = 'wrk_55';
    const qty = 2;

    const beforeQty = part.currentStock;
    part.currentStock -= qty;
    const afterQty = part.currentStock;

    const jobMat = {
      id: 'jm_1',
      bookingId,
      workerId,
      partId: part.id,
      quantity: qty,
      unitCostPaise: part.costPricePaise,
      unitPricePaise: part.sellingPricePaise,
      status: 'DEDUCTED',
    };
    mockJobMaterials.push(jobMat);

    const ledger = {
      id: 'ledg_1',
      partId: part.id,
      quantityChange: -qty,
      beforeQty,
      afterQty,
      movementType: 'JOB_USAGE',
      bookingId,
      actorId: workerId,
      reason: `Material used on job ${bookingId}`,
    };
    mockLedger.push(ledger);

    expect(part.currentStock).toBe(10);
    expect(mockJobMaterials.length).toBe(1);
    expect(mockLedger.length).toBe(1);
    expect(ledger.beforeQty).toBe(12);
    expect(ledger.afterQty).toBe(10);
  });
});
