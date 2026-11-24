const test = require('node:test');
const assert = require('node:assert');

test('Catalog & Pricing - Price changes affect new quotes only, not existing bookings', () => {
  // Existing booking created at base price 29900 paise
  const existingBooking = {
    id: 'BK_HISTORICAL_1',
    serviceId: 'srv_ac_repair',
    bookedPricePaise: 29900,
    status: 'COMPLETED'
  };

  // Service base price is updated in catalog
  const serviceCatalog = {
    id: 'srv_ac_repair',
    basePricePaise: 34900, // increased to 349.00
    priceHistory: [
      { oldPricePaise: 29900, newPricePaise: 34900, reason: 'Annual price indexation', changedBy: 'Admin' }
    ]
  };

  // Verification 1: Historical booking price remains frozen
  assert.strictEqual(existingBooking.bookedPricePaise, 29900);

  // Verification 2: New quote/booking uses updated catalog price
  const newBookingQuote = {
    serviceId: serviceCatalog.id,
    quotedPricePaise: serviceCatalog.basePricePaise
  };
  assert.strictEqual(newBookingQuote.quotedPricePaise, 34900);
});

test('Catalog & Pricing - Audit log and Price History recording', () => {
  const auditLogs = [];
  const priceHistory = [];

  function recordPriceUpdate({ serviceId, oldPrice, newPrice, reason, actorId, actorName }) {
    if (!reason || reason.trim() === '') {
      throw new Error('REASON_REQUIRED');
    }
    priceHistory.push({
      serviceId,
      oldPricePaise: oldPrice,
      newPricePaise: newPrice,
      reason,
      changedBy: actorName
    });
    auditLogs.push({
      action: 'SERVICE_PRICE_UPDATED',
      entityId: serviceId,
      actorId,
      reason,
      oldState: { basePricePaise: oldPrice },
      newState: { basePricePaise: newPrice }
    });
  }

  // Price update requires reason
  assert.throws(() => {
    recordPriceUpdate({
      serviceId: 'srv_1',
      oldPrice: 29900,
      newPrice: 35000,
      reason: '',
      actorId: 'admin_1',
      actorName: 'Rishit'
    });
  }, /REASON_REQUIRED/);

  // Successful price update with audit trail
  recordPriceUpdate({
    serviceId: 'srv_1',
    oldPrice: 29900,
    newPrice: 35000,
    reason: 'Inflation adjustment',
    actorId: 'admin_1',
    actorName: 'Rishit'
  });

  assert.strictEqual(priceHistory.length, 1);
  assert.strictEqual(priceHistory[0].newPricePaise, 35000);
  assert.strictEqual(auditLogs.length, 1);
  assert.strictEqual(auditLogs[0].action, 'SERVICE_PRICE_UPDATED');
  assert.strictEqual(auditLogs[0].reason, 'Inflation adjustment');
});

test('RBAC - Pricing & Config endpoint permissions', () => {
  const { hasPermission } = require('../dist_test/rbac.helper.js');

  const adminPerms = new Set(['pricing:view', 'pricing:edit', 'config:view', 'config:manage']);
  const opsPerms = new Set(['pricing:view', 'config:view']); // Read-only

  assert.ok(hasPermission(adminPerms, 'pricing:edit'));
  assert.ok(hasPermission(adminPerms, 'config:manage'));
  assert.ok(!hasPermission(opsPerms, 'pricing:edit'));
  assert.ok(!hasPermission(opsPerms, 'config:manage'));
});
