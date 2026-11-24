import { describe, it, expect } from 'vitest';
import {
  RBAC_MODULES,
  RBAC_ACTIONS,
  ALL_ROLES,
  getPresetPermissions,
  getEffectivePermissions,
  hasPermission,
  maskPhone,
  maskEmail
} from '../src/utils/rbac.helper.js';

describe('RBAC Matrix', () => {
  it('RBAC - Dimensions & Roles', () => {
    expect(RBAC_MODULES.length).toBe(26);
    expect(RBAC_ACTIONS.length).toBe(8);
    expect(ALL_ROLES.length).toBe(6);
  });

  it('RBAC - Presets coverage', () => {
    const superAdmin = getPresetPermissions('SUPER_ADMIN');
    expect(superAdmin.includes('*')).toBe(true);

    const admin = getPresetPermissions('ADMIN');
    expect(admin.includes('bookings:view')).toBe(true);
    expect(admin.includes('roles:edit')).toBe(false);
    expect(admin.includes('controls:edit')).toBe(false);

    const finance = getPresetPermissions('FINANCE');
    expect(finance.includes('payments:view')).toBe(true);
    expect(finance.includes('reports:view')).toBe(true);
    expect(finance.includes('workers:delete')).toBe(false);

    const ops = getPresetPermissions('OPS');
    expect(ops.includes('bookings:create')).toBe(true);
    expect(ops.includes('workers:view')).toBe(true);
    expect(ops.includes('payments:edit')).toBe(false);

    const support = getPresetPermissions('SUPPORT');
    expect(support.includes('support:edit')).toBe(true);
    expect(support.includes('customers:view')).toBe(true);
    expect(support.includes('staff:edit')).toBe(false);

    const content = getPresetPermissions('CONTENT');
    expect(content.includes('banners:create')).toBe(true);
    expect(content.includes('notifications:edit')).toBe(true);
    expect(content.includes('bookings:delete')).toBe(false);
  });

  it('RBAC - Effective permissions & Custom overrides', () => {
    const effective = getEffectivePermissions('OPS', ['payments:view', '-bookings:manage', '-bookings:delete']);
    expect(hasPermission(effective, 'payments:view')).toBe(true);
    expect(hasPermission(effective, 'bookings:delete')).toBe(false);
    expect(hasPermission(effective, 'bookings:create')).toBe(true);
  });

  it('RBAC - Security Guards & Masking', () => {
    expect(maskPhone('+919876543210')).toBe('+91 98****3210');
    expect(maskEmail('admin@fixkaro.in')).toBe('a***n@fixkaro.in');
  });
});
