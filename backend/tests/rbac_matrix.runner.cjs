const test = require('node:test');
const assert = require('node:assert');
const {
  RBAC_MODULES,
  RBAC_ACTIONS,
  ALL_ROLES,
  getPresetPermissions,
  getEffectivePermissions,
  hasPermission,
  maskPhone,
  maskEmail
} = require('../dist_test/rbac.helper.js');

test('RBAC - Dimensions & Roles', () => {
  assert.strictEqual(RBAC_MODULES.length, 25, '25 modules');
  assert.strictEqual(RBAC_ACTIONS.length, 7, '7 actions');
  assert.strictEqual(ALL_ROLES.length, 6, '6 roles');
});

test('RBAC - Presets coverage', () => {
  const superAdmin = getPresetPermissions('SUPER_ADMIN');
  assert.ok(superAdmin.includes('*'), 'SUPER_ADMIN has wildcard');

  const admin = getPresetPermissions('ADMIN');
  assert.ok(admin.includes('bookings:view'));
  assert.ok(!admin.includes('roles:edit'), 'ADMIN cannot edit roles');
  assert.ok(!admin.includes('controls:edit'), 'ADMIN cannot edit controls');

  const finance = getPresetPermissions('FINANCE');
  assert.ok(finance.includes('payments:view'));
  assert.ok(finance.includes('reports:view'));
  assert.ok(!finance.includes('workers:delete'));

  const ops = getPresetPermissions('OPS');
  assert.ok(ops.includes('bookings:create'));
  assert.ok(ops.includes('workers:view'));
  assert.ok(!ops.includes('payments:edit'));

  const support = getPresetPermissions('SUPPORT');
  assert.ok(support.includes('support:edit'));
  assert.ok(support.includes('customers:view'));
  assert.ok(!support.includes('staff:edit'));

  const content = getPresetPermissions('CONTENT');
  assert.ok(content.includes('banners:create'));
  assert.ok(content.includes('notifications:edit'));
  assert.ok(!content.includes('bookings:delete'));
});

test('RBAC - Effective permissions & Custom overrides', () => {
  const effective = getEffectivePermissions('OPS', ['payments:view', '-bookings:delete']);
  assert.ok(hasPermission(effective, 'payments:view'), 'Added custom payment view');
  assert.ok(!hasPermission(effective, 'bookings:delete'), 'Revoked bookings delete');
  assert.ok(hasPermission(effective, 'bookings:create'), 'Retained base ops perm');
});

test('RBAC - Security Guards & Masking', () => {
  assert.strictEqual(maskPhone('+919876543210'), '+91 98****3210');
  assert.strictEqual(maskEmail('admin@fixkaro.in'), 'a***n@fixkaro.in');
});
