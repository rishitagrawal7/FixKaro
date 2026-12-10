-- Migration: 20261028200000_staff_roles_access
-- Additive, idempotent seed for Staff, Roles, and Granular Permission Access Control

-- 1. Extend admin_users table for per-user custom overrides and lifecycle fields
ALTER TABLE "admin_users" ADD COLUMN IF NOT EXISTS "custom_permissions" TEXT[] NOT NULL DEFAULT '{}';
ALTER TABLE "admin_users" ADD COLUMN IF NOT EXISTS "last_active_at" TIMESTAMPTZ;
ALTER TABLE "admin_users" ADD COLUMN IF NOT EXISTS "invited_at" TIMESTAMPTZ;

-- 2. Seed Standard Roles
INSERT INTO "roles" ("id", "name", "description") VALUES
  (gen_random_uuid(), 'SUPER_ADMIN', 'Full system access across all modules and actions'),
  (gen_random_uuid(), 'ADMIN', 'Administrative access excluding root roles, controls, and fees'),
  (gen_random_uuid(), 'FINANCE', 'Financial management, money hub, pricing, and financial reports'),
  (gen_random_uuid(), 'OPS', 'Operations, bookings dispatch, worker management, and customer care'),
  (gen_random_uuid(), 'SUPPORT', 'Customer support, dispute resolution, tickets, and refund requests'),
  (gen_random_uuid(), 'CONTENT', 'Content management, banners, notifications, and service catalogs')
ON CONFLICT ("name") DO NOTHING;

-- 3. Seed Granular Permissions (Module x Action)
INSERT INTO "permissions" ("id", "code", "description") VALUES
  (gen_random_uuid(), 'dashboard:view', 'VIEW operations on dashboard'),
  (gen_random_uuid(), 'dashboard:create', 'CREATE operations on dashboard'),
  (gen_random_uuid(), 'dashboard:edit', 'EDIT operations on dashboard'),
  (gen_random_uuid(), 'dashboard:delete', 'DELETE operations on dashboard'),
  (gen_random_uuid(), 'dashboard:approve', 'APPROVE operations on dashboard'),
  (gen_random_uuid(), 'dashboard:export', 'EXPORT operations on dashboard'),
  (gen_random_uuid(), 'dashboard:reveal_pii', 'REVEAL_PII operations on dashboard'),
  (gen_random_uuid(), 'bookings:view', 'VIEW operations on bookings'),
  (gen_random_uuid(), 'bookings:create', 'CREATE operations on bookings'),
  (gen_random_uuid(), 'bookings:edit', 'EDIT operations on bookings'),
  (gen_random_uuid(), 'bookings:delete', 'DELETE operations on bookings'),
  (gen_random_uuid(), 'bookings:approve', 'APPROVE operations on bookings'),
  (gen_random_uuid(), 'bookings:export', 'EXPORT operations on bookings'),
  (gen_random_uuid(), 'bookings:reveal_pii', 'REVEAL_PII operations on bookings'),
  (gen_random_uuid(), 'dispatch:view', 'VIEW operations on dispatch'),
  (gen_random_uuid(), 'dispatch:create', 'CREATE operations on dispatch'),
  (gen_random_uuid(), 'dispatch:edit', 'EDIT operations on dispatch'),
  (gen_random_uuid(), 'dispatch:delete', 'DELETE operations on dispatch'),
  (gen_random_uuid(), 'dispatch:approve', 'APPROVE operations on dispatch'),
  (gen_random_uuid(), 'dispatch:export', 'EXPORT operations on dispatch'),
  (gen_random_uuid(), 'dispatch:reveal_pii', 'REVEAL_PII operations on dispatch'),
  (gen_random_uuid(), 'workers:view', 'VIEW operations on workers'),
  (gen_random_uuid(), 'workers:create', 'CREATE operations on workers'),
  (gen_random_uuid(), 'workers:edit', 'EDIT operations on workers'),
  (gen_random_uuid(), 'workers:delete', 'DELETE operations on workers'),
  (gen_random_uuid(), 'workers:approve', 'APPROVE operations on workers'),
  (gen_random_uuid(), 'workers:export', 'EXPORT operations on workers'),
  (gen_random_uuid(), 'workers:reveal_pii', 'REVEAL_PII operations on workers'),
  (gen_random_uuid(), 'kyc:view', 'VIEW operations on kyc'),
  (gen_random_uuid(), 'kyc:create', 'CREATE operations on kyc'),
  (gen_random_uuid(), 'kyc:edit', 'EDIT operations on kyc'),
  (gen_random_uuid(), 'kyc:delete', 'DELETE operations on kyc'),
  (gen_random_uuid(), 'kyc:approve', 'APPROVE operations on kyc'),
  (gen_random_uuid(), 'kyc:export', 'EXPORT operations on kyc'),
  (gen_random_uuid(), 'kyc:reveal_pii', 'REVEAL_PII operations on kyc'),
  (gen_random_uuid(), 'customers:view', 'VIEW operations on customers'),
  (gen_random_uuid(), 'customers:create', 'CREATE operations on customers'),
  (gen_random_uuid(), 'customers:edit', 'EDIT operations on customers'),
  (gen_random_uuid(), 'customers:delete', 'DELETE operations on customers'),
  (gen_random_uuid(), 'customers:approve', 'APPROVE operations on customers'),
  (gen_random_uuid(), 'customers:export', 'EXPORT operations on customers'),
  (gen_random_uuid(), 'customers:reveal_pii', 'REVEAL_PII operations on customers'),
  (gen_random_uuid(), 'services:view', 'VIEW operations on services'),
  (gen_random_uuid(), 'services:create', 'CREATE operations on services'),
  (gen_random_uuid(), 'services:edit', 'EDIT operations on services'),
  (gen_random_uuid(), 'services:delete', 'DELETE operations on services'),
  (gen_random_uuid(), 'services:approve', 'APPROVE operations on services'),
  (gen_random_uuid(), 'services:export', 'EXPORT operations on services'),
  (gen_random_uuid(), 'services:reveal_pii', 'REVEAL_PII operations on services'),
  (gen_random_uuid(), 'pricing:view', 'VIEW operations on pricing'),
  (gen_random_uuid(), 'pricing:create', 'CREATE operations on pricing'),
  (gen_random_uuid(), 'pricing:edit', 'EDIT operations on pricing'),
  (gen_random_uuid(), 'pricing:delete', 'DELETE operations on pricing'),
  (gen_random_uuid(), 'pricing:approve', 'APPROVE operations on pricing'),
  (gen_random_uuid(), 'pricing:export', 'EXPORT operations on pricing'),
  (gen_random_uuid(), 'pricing:reveal_pii', 'REVEAL_PII operations on pricing'),
  (gen_random_uuid(), 'coupons:view', 'VIEW operations on coupons'),
  (gen_random_uuid(), 'coupons:create', 'CREATE operations on coupons'),
  (gen_random_uuid(), 'coupons:edit', 'EDIT operations on coupons'),
  (gen_random_uuid(), 'coupons:delete', 'DELETE operations on coupons'),
  (gen_random_uuid(), 'coupons:approve', 'APPROVE operations on coupons'),
  (gen_random_uuid(), 'coupons:export', 'EXPORT operations on coupons'),
  (gen_random_uuid(), 'coupons:reveal_pii', 'REVEAL_PII operations on coupons'),
  (gen_random_uuid(), 'payments:view', 'VIEW operations on payments'),
  (gen_random_uuid(), 'payments:create', 'CREATE operations on payments'),
  (gen_random_uuid(), 'payments:edit', 'EDIT operations on payments'),
  (gen_random_uuid(), 'payments:delete', 'DELETE operations on payments'),
  (gen_random_uuid(), 'payments:approve', 'APPROVE operations on payments'),
  (gen_random_uuid(), 'payments:export', 'EXPORT operations on payments'),
  (gen_random_uuid(), 'payments:reveal_pii', 'REVEAL_PII operations on payments'),
  (gen_random_uuid(), 'payouts:view', 'VIEW operations on payouts'),
  (gen_random_uuid(), 'payouts:create', 'CREATE operations on payouts'),
  (gen_random_uuid(), 'payouts:edit', 'EDIT operations on payouts'),
  (gen_random_uuid(), 'payouts:delete', 'DELETE operations on payouts'),
  (gen_random_uuid(), 'payouts:approve', 'APPROVE operations on payouts'),
  (gen_random_uuid(), 'payouts:export', 'EXPORT operations on payouts'),
  (gen_random_uuid(), 'payouts:reveal_pii', 'REVEAL_PII operations on payouts'),
  (gen_random_uuid(), 'cash_collection:view', 'VIEW operations on cash collection'),
  (gen_random_uuid(), 'cash_collection:create', 'CREATE operations on cash collection'),
  (gen_random_uuid(), 'cash_collection:edit', 'EDIT operations on cash collection'),
  (gen_random_uuid(), 'cash_collection:delete', 'DELETE operations on cash collection'),
  (gen_random_uuid(), 'cash_collection:approve', 'APPROVE operations on cash collection'),
  (gen_random_uuid(), 'cash_collection:export', 'EXPORT operations on cash collection'),
  (gen_random_uuid(), 'cash_collection:reveal_pii', 'REVEAL_PII operations on cash collection'),
  (gen_random_uuid(), 'refunds:view', 'VIEW operations on refunds'),
  (gen_random_uuid(), 'refunds:create', 'CREATE operations on refunds'),
  (gen_random_uuid(), 'refunds:edit', 'EDIT operations on refunds'),
  (gen_random_uuid(), 'refunds:delete', 'DELETE operations on refunds'),
  (gen_random_uuid(), 'refunds:approve', 'APPROVE operations on refunds'),
  (gen_random_uuid(), 'refunds:export', 'EXPORT operations on refunds'),
  (gen_random_uuid(), 'refunds:reveal_pii', 'REVEAL_PII operations on refunds'),
  (gen_random_uuid(), 'reviews:view', 'VIEW operations on reviews'),
  (gen_random_uuid(), 'reviews:create', 'CREATE operations on reviews'),
  (gen_random_uuid(), 'reviews:edit', 'EDIT operations on reviews'),
  (gen_random_uuid(), 'reviews:delete', 'DELETE operations on reviews'),
  (gen_random_uuid(), 'reviews:approve', 'APPROVE operations on reviews'),
  (gen_random_uuid(), 'reviews:export', 'EXPORT operations on reviews'),
  (gen_random_uuid(), 'reviews:reveal_pii', 'REVEAL_PII operations on reviews'),
  (gen_random_uuid(), 'notifications:view', 'VIEW operations on notifications'),
  (gen_random_uuid(), 'notifications:create', 'CREATE operations on notifications'),
  (gen_random_uuid(), 'notifications:edit', 'EDIT operations on notifications'),
  (gen_random_uuid(), 'notifications:delete', 'DELETE operations on notifications'),
  (gen_random_uuid(), 'notifications:approve', 'APPROVE operations on notifications'),
  (gen_random_uuid(), 'notifications:export', 'EXPORT operations on notifications'),
  (gen_random_uuid(), 'notifications:reveal_pii', 'REVEAL_PII operations on notifications'),
  (gen_random_uuid(), 'banners:view', 'VIEW operations on banners'),
  (gen_random_uuid(), 'banners:create', 'CREATE operations on banners'),
  (gen_random_uuid(), 'banners:edit', 'EDIT operations on banners'),
  (gen_random_uuid(), 'banners:delete', 'DELETE operations on banners'),
  (gen_random_uuid(), 'banners:approve', 'APPROVE operations on banners'),
  (gen_random_uuid(), 'banners:export', 'EXPORT operations on banners'),
  (gen_random_uuid(), 'banners:reveal_pii', 'REVEAL_PII operations on banners'),
  (gen_random_uuid(), 'app_config:view', 'VIEW operations on app config'),
  (gen_random_uuid(), 'app_config:create', 'CREATE operations on app config'),
  (gen_random_uuid(), 'app_config:edit', 'EDIT operations on app config'),
  (gen_random_uuid(), 'app_config:delete', 'DELETE operations on app config'),
  (gen_random_uuid(), 'app_config:approve', 'APPROVE operations on app config'),
  (gen_random_uuid(), 'app_config:export', 'EXPORT operations on app config'),
  (gen_random_uuid(), 'app_config:reveal_pii', 'REVEAL_PII operations on app config'),
  (gen_random_uuid(), 'support:view', 'VIEW operations on support'),
  (gen_random_uuid(), 'support:create', 'CREATE operations on support'),
  (gen_random_uuid(), 'support:edit', 'EDIT operations on support'),
  (gen_random_uuid(), 'support:delete', 'DELETE operations on support'),
  (gen_random_uuid(), 'support:approve', 'APPROVE operations on support'),
  (gen_random_uuid(), 'support:export', 'EXPORT operations on support'),
  (gen_random_uuid(), 'support:reveal_pii', 'REVEAL_PII operations on support'),
  (gen_random_uuid(), 'disputes:view', 'VIEW operations on disputes'),
  (gen_random_uuid(), 'disputes:create', 'CREATE operations on disputes'),
  (gen_random_uuid(), 'disputes:edit', 'EDIT operations on disputes'),
  (gen_random_uuid(), 'disputes:delete', 'DELETE operations on disputes'),
  (gen_random_uuid(), 'disputes:approve', 'APPROVE operations on disputes'),
  (gen_random_uuid(), 'disputes:export', 'EXPORT operations on disputes'),
  (gen_random_uuid(), 'disputes:reveal_pii', 'REVEAL_PII operations on disputes'),
  (gen_random_uuid(), 'settings:view', 'VIEW operations on settings'),
  (gen_random_uuid(), 'settings:create', 'CREATE operations on settings'),
  (gen_random_uuid(), 'settings:edit', 'EDIT operations on settings'),
  (gen_random_uuid(), 'settings:delete', 'DELETE operations on settings'),
  (gen_random_uuid(), 'settings:approve', 'APPROVE operations on settings'),
  (gen_random_uuid(), 'settings:export', 'EXPORT operations on settings'),
  (gen_random_uuid(), 'settings:reveal_pii', 'REVEAL_PII operations on settings'),
  (gen_random_uuid(), 'controls:view', 'VIEW operations on controls'),
  (gen_random_uuid(), 'controls:create', 'CREATE operations on controls'),
  (gen_random_uuid(), 'controls:edit', 'EDIT operations on controls'),
  (gen_random_uuid(), 'controls:delete', 'DELETE operations on controls'),
  (gen_random_uuid(), 'controls:approve', 'APPROVE operations on controls'),
  (gen_random_uuid(), 'controls:export', 'EXPORT operations on controls'),
  (gen_random_uuid(), 'controls:reveal_pii', 'REVEAL_PII operations on controls'),
  (gen_random_uuid(), 'staff:view', 'VIEW operations on staff'),
  (gen_random_uuid(), 'staff:create', 'CREATE operations on staff'),
  (gen_random_uuid(), 'staff:edit', 'EDIT operations on staff'),
  (gen_random_uuid(), 'staff:delete', 'DELETE operations on staff'),
  (gen_random_uuid(), 'staff:approve', 'APPROVE operations on staff'),
  (gen_random_uuid(), 'staff:export', 'EXPORT operations on staff'),
  (gen_random_uuid(), 'staff:reveal_pii', 'REVEAL_PII operations on staff'),
  (gen_random_uuid(), 'roles:view', 'VIEW operations on roles'),
  (gen_random_uuid(), 'roles:create', 'CREATE operations on roles'),
  (gen_random_uuid(), 'roles:edit', 'EDIT operations on roles'),
  (gen_random_uuid(), 'roles:delete', 'DELETE operations on roles'),
  (gen_random_uuid(), 'roles:approve', 'APPROVE operations on roles'),
  (gen_random_uuid(), 'roles:export', 'EXPORT operations on roles'),
  (gen_random_uuid(), 'roles:reveal_pii', 'REVEAL_PII operations on roles'),
  (gen_random_uuid(), 'audit_logs:view', 'VIEW operations on audit logs'),
  (gen_random_uuid(), 'audit_logs:create', 'CREATE operations on audit logs'),
  (gen_random_uuid(), 'audit_logs:edit', 'EDIT operations on audit logs'),
  (gen_random_uuid(), 'audit_logs:delete', 'DELETE operations on audit logs'),
  (gen_random_uuid(), 'audit_logs:approve', 'APPROVE operations on audit logs'),
  (gen_random_uuid(), 'audit_logs:export', 'EXPORT operations on audit logs'),
  (gen_random_uuid(), 'audit_logs:reveal_pii', 'REVEAL_PII operations on audit logs'),
  (gen_random_uuid(), 'reports:view', 'VIEW operations on reports'),
  (gen_random_uuid(), 'reports:create', 'CREATE operations on reports'),
  (gen_random_uuid(), 'reports:edit', 'EDIT operations on reports'),
  (gen_random_uuid(), 'reports:delete', 'DELETE operations on reports'),
  (gen_random_uuid(), 'reports:approve', 'APPROVE operations on reports'),
  (gen_random_uuid(), 'reports:export', 'EXPORT operations on reports'),
  (gen_random_uuid(), 'reports:reveal_pii', 'REVEAL_PII operations on reports'),
  (gen_random_uuid(), '*', 'Super Administrator wildcard authority'),
  (gen_random_uuid(), 'bookings:assign', 'Assign worker to booking'),
  (gen_random_uuid(), 'bookings:manage', 'Manage bookings operational status'),
  (gen_random_uuid(), 'workers:kyc', 'Review worker KYC documents'),
  (gen_random_uuid(), 'workers:payouts', 'Manage worker payouts and disbursements'),
  (gen_random_uuid(), 'workers:manage', 'Manage worker profile and activation'),
  (gen_random_uuid(), 'customers:manage', 'Manage customer status and profile'),
  (gen_random_uuid(), 'services:manage', 'Create and update catalog services'),
  (gen_random_uuid(), 'payments:refund', 'Process payment refunds'),
  (gen_random_uuid(), 'staff:manage', 'Manage staff accounts and permissions'),
  (gen_random_uuid(), 'audit:view', 'View audit logs'),
  (gen_random_uuid(), 'config:manage', 'Manage platform and application configurations')
ON CONFLICT ("code") DO NOTHING;

-- 4. Link Role Permissions for Presets
DO $$
DECLARE
  v_role_id UUID;
  v_perm_code TEXT;
  v_perm_codes TEXT[] := ARRAY['dashboard:view', 'dashboard:create', 'dashboard:edit', 'dashboard:delete', 'dashboard:approve', 'dashboard:export', 'dashboard:reveal_pii', 'bookings:view', 'bookings:create', 'bookings:edit', 'bookings:delete', 'bookings:approve', 'bookings:export', 'bookings:reveal_pii', 'dispatch:view', 'dispatch:create', 'dispatch:edit', 'dispatch:delete', 'dispatch:approve', 'dispatch:export', 'dispatch:reveal_pii', 'workers:view', 'workers:create', 'workers:edit', 'workers:delete', 'workers:approve', 'workers:export', 'workers:reveal_pii', 'kyc:view', 'kyc:create', 'kyc:edit', 'kyc:delete', 'kyc:approve', 'kyc:export', 'kyc:reveal_pii', 'customers:view', 'customers:create', 'customers:edit', 'customers:delete', 'customers:approve', 'customers:export', 'customers:reveal_pii', 'services:view', 'services:create', 'services:edit', 'services:delete', 'services:approve', 'services:export', 'services:reveal_pii', 'pricing:view', 'pricing:create', 'pricing:edit', 'pricing:delete', 'pricing:approve', 'pricing:export', 'pricing:reveal_pii', 'coupons:view', 'coupons:create', 'coupons:edit', 'coupons:delete', 'coupons:approve', 'coupons:export', 'coupons:reveal_pii', 'payments:view', 'payments:create', 'payments:edit', 'payments:delete', 'payments:approve', 'payments:export', 'payments:reveal_pii', 'payouts:view', 'payouts:create', 'payouts:edit', 'payouts:delete', 'payouts:approve', 'payouts:export', 'payouts:reveal_pii', 'cash_collection:view', 'cash_collection:create', 'cash_collection:edit', 'cash_collection:delete', 'cash_collection:approve', 'cash_collection:export', 'cash_collection:reveal_pii', 'refunds:view', 'refunds:create', 'refunds:edit', 'refunds:delete', 'refunds:approve', 'refunds:export', 'refunds:reveal_pii', 'reviews:view', 'reviews:create', 'reviews:edit', 'reviews:delete', 'reviews:approve', 'reviews:export', 'reviews:reveal_pii', 'notifications:view', 'notifications:create', 'notifications:edit', 'notifications:delete', 'notifications:approve', 'notifications:export', 'notifications:reveal_pii', 'banners:view', 'banners:create', 'banners:edit', 'banners:delete', 'banners:approve', 'banners:export', 'banners:reveal_pii', 'app_config:view', 'app_config:create', 'app_config:edit', 'app_config:delete', 'app_config:approve', 'app_config:export', 'app_config:reveal_pii', 'support:view', 'support:create', 'support:edit', 'support:delete', 'support:approve', 'support:export', 'support:reveal_pii', 'disputes:view', 'disputes:create', 'disputes:edit', 'disputes:delete', 'disputes:approve', 'disputes:export', 'disputes:reveal_pii', 'settings:view', 'settings:create', 'settings:edit', 'settings:delete', 'settings:approve', 'settings:export', 'settings:reveal_pii', 'controls:view', 'controls:create', 'controls:edit', 'controls:delete', 'controls:approve', 'controls:export', 'controls:reveal_pii', 'staff:view', 'staff:create', 'staff:edit', 'staff:delete', 'staff:approve', 'staff:export', 'staff:reveal_pii', 'roles:view', 'roles:create', 'roles:edit', 'roles:delete', 'roles:approve', 'roles:export', 'roles:reveal_pii', 'audit_logs:view', 'audit_logs:create', 'audit_logs:edit', 'audit_logs:delete', 'audit_logs:approve', 'audit_logs:export', 'audit_logs:reveal_pii', 'reports:view', 'reports:create', 'reports:edit', 'reports:delete', 'reports:approve', 'reports:export', 'reports:reveal_pii', '*', 'bookings:assign', 'bookings:manage', 'workers:kyc', 'workers:payouts', 'workers:manage', 'customers:manage', 'services:manage', 'payments:refund', 'staff:manage', 'audit:view', 'config:manage'];
BEGIN
  SELECT "id" INTO v_role_id FROM "roles" WHERE "name" = 'SUPER_ADMIN';
  IF v_role_id IS NOT NULL THEN
    FOREACH v_perm_code IN ARRAY v_perm_codes
    LOOP
      INSERT INTO "role_permissions" ("role_id", "permission_id")
      SELECT v_role_id, p."id"
      FROM "permissions" p
      WHERE p."code" = v_perm_code
      ON CONFLICT ("role_id", "permission_id") DO NOTHING;
    END LOOP;
  END IF;
END $$;

DO $$
DECLARE
  v_role_id UUID;
  v_perm_code TEXT;
  v_perm_codes TEXT[] := ARRAY['dashboard:view', 'dashboard:create', 'dashboard:edit', 'dashboard:delete', 'dashboard:approve', 'dashboard:export', 'dashboard:reveal_pii', 'bookings:view', 'bookings:create', 'bookings:edit', 'bookings:delete', 'bookings:approve', 'bookings:export', 'bookings:reveal_pii', 'dispatch:view', 'dispatch:create', 'dispatch:edit', 'dispatch:delete', 'dispatch:approve', 'dispatch:export', 'dispatch:reveal_pii', 'workers:view', 'workers:create', 'workers:edit', 'workers:delete', 'workers:approve', 'workers:export', 'workers:reveal_pii', 'kyc:view', 'kyc:create', 'kyc:edit', 'kyc:delete', 'kyc:approve', 'kyc:export', 'kyc:reveal_pii', 'customers:view', 'customers:create', 'customers:edit', 'customers:delete', 'customers:approve', 'customers:export', 'customers:reveal_pii', 'services:view', 'services:create', 'services:edit', 'services:delete', 'services:approve', 'services:export', 'services:reveal_pii', 'pricing:view', 'pricing:create', 'pricing:edit', 'pricing:delete', 'pricing:approve', 'pricing:export', 'pricing:reveal_pii', 'coupons:view', 'coupons:create', 'coupons:edit', 'coupons:delete', 'coupons:approve', 'coupons:export', 'coupons:reveal_pii', 'payments:view', 'payments:create', 'payments:edit', 'payments:delete', 'payments:approve', 'payments:export', 'payments:reveal_pii', 'payouts:view', 'payouts:create', 'payouts:edit', 'payouts:delete', 'payouts:approve', 'payouts:export', 'payouts:reveal_pii', 'cash_collection:view', 'cash_collection:create', 'cash_collection:edit', 'cash_collection:delete', 'cash_collection:approve', 'cash_collection:export', 'cash_collection:reveal_pii', 'refunds:view', 'refunds:create', 'refunds:edit', 'refunds:delete', 'refunds:approve', 'refunds:export', 'refunds:reveal_pii', 'reviews:view', 'reviews:create', 'reviews:edit', 'reviews:delete', 'reviews:approve', 'reviews:export', 'reviews:reveal_pii', 'notifications:view', 'notifications:create', 'notifications:edit', 'notifications:delete', 'notifications:approve', 'notifications:export', 'notifications:reveal_pii', 'banners:view', 'banners:create', 'banners:edit', 'banners:delete', 'banners:approve', 'banners:export', 'banners:reveal_pii', 'app_config:view', 'app_config:create', 'app_config:edit', 'app_config:delete', 'app_config:approve', 'app_config:export', 'app_config:reveal_pii', 'support:view', 'support:create', 'support:edit', 'support:delete', 'support:approve', 'support:export', 'support:reveal_pii', 'disputes:view', 'disputes:create', 'disputes:edit', 'disputes:delete', 'disputes:approve', 'disputes:export', 'disputes:reveal_pii', 'settings:view', 'settings:create', 'settings:approve', 'settings:export', 'settings:reveal_pii', 'staff:view', 'staff:create', 'staff:edit', 'staff:delete', 'staff:approve', 'staff:export', 'staff:reveal_pii', 'audit_logs:view', 'audit_logs:create', 'audit_logs:edit', 'audit_logs:delete', 'audit_logs:approve', 'audit_logs:export', 'audit_logs:reveal_pii', 'reports:view', 'reports:create', 'reports:edit', 'reports:delete', 'reports:approve', 'reports:export', 'reports:reveal_pii', 'bookings:assign', 'bookings:manage', 'workers:kyc', 'workers:payouts', 'workers:manage', 'customers:manage', 'services:manage', 'payments:refund', 'staff:manage', 'audit:view', 'config:manage'];
BEGIN
  SELECT "id" INTO v_role_id FROM "roles" WHERE "name" = 'ADMIN';
  IF v_role_id IS NOT NULL THEN
    FOREACH v_perm_code IN ARRAY v_perm_codes
    LOOP
      INSERT INTO "role_permissions" ("role_id", "permission_id")
      SELECT v_role_id, p."id"
      FROM "permissions" p
      WHERE p."code" = v_perm_code
      ON CONFLICT ("role_id", "permission_id") DO NOTHING;
    END LOOP;
  END IF;
END $$;

DO $$
DECLARE
  v_role_id UUID;
  v_perm_code TEXT;
  v_perm_codes TEXT[] := ARRAY['dashboard:view', 'pricing:view', 'pricing:create', 'pricing:edit', 'pricing:delete', 'pricing:approve', 'pricing:export', 'pricing:reveal_pii', 'coupons:view', 'coupons:create', 'coupons:edit', 'coupons:delete', 'coupons:approve', 'coupons:export', 'coupons:reveal_pii', 'payments:view', 'payments:create', 'payments:edit', 'payments:delete', 'payments:approve', 'payments:export', 'payments:reveal_pii', 'payouts:view', 'payouts:create', 'payouts:edit', 'payouts:delete', 'payouts:approve', 'payouts:export', 'payouts:reveal_pii', 'cash_collection:view', 'cash_collection:create', 'cash_collection:edit', 'cash_collection:delete', 'cash_collection:approve', 'cash_collection:export', 'cash_collection:reveal_pii', 'refunds:view', 'refunds:create', 'refunds:edit', 'refunds:delete', 'refunds:approve', 'refunds:export', 'refunds:reveal_pii', 'audit_logs:view', 'reports:view', 'reports:create', 'reports:edit', 'reports:delete', 'reports:approve', 'reports:export', 'reports:reveal_pii', 'workers:payouts', 'payments:refund', 'audit:view'];
BEGIN
  SELECT "id" INTO v_role_id FROM "roles" WHERE "name" = 'FINANCE';
  IF v_role_id IS NOT NULL THEN
    FOREACH v_perm_code IN ARRAY v_perm_codes
    LOOP
      INSERT INTO "role_permissions" ("role_id", "permission_id")
      SELECT v_role_id, p."id"
      FROM "permissions" p
      WHERE p."code" = v_perm_code
      ON CONFLICT ("role_id", "permission_id") DO NOTHING;
    END LOOP;
  END IF;
END $$;

DO $$
DECLARE
  v_role_id UUID;
  v_perm_code TEXT;
  v_perm_codes TEXT[] := ARRAY['dashboard:view', 'bookings:view', 'bookings:create', 'bookings:edit', 'bookings:delete', 'bookings:approve', 'bookings:export', 'bookings:reveal_pii', 'dispatch:view', 'dispatch:create', 'dispatch:edit', 'dispatch:delete', 'dispatch:approve', 'dispatch:export', 'dispatch:reveal_pii', 'workers:view', 'workers:create', 'workers:edit', 'workers:delete', 'workers:approve', 'workers:export', 'workers:reveal_pii', 'kyc:view', 'kyc:create', 'kyc:edit', 'kyc:delete', 'kyc:approve', 'kyc:export', 'kyc:reveal_pii', 'customers:view', 'customers:create', 'customers:edit', 'customers:delete', 'customers:approve', 'customers:export', 'customers:reveal_pii', 'reviews:view', 'notifications:view', 'support:view', 'disputes:view', 'reports:view', 'bookings:assign', 'bookings:manage', 'workers:kyc', 'workers:payouts', 'workers:manage', 'customers:manage'];
BEGIN
  SELECT "id" INTO v_role_id FROM "roles" WHERE "name" = 'OPS';
  IF v_role_id IS NOT NULL THEN
    FOREACH v_perm_code IN ARRAY v_perm_codes
    LOOP
      INSERT INTO "role_permissions" ("role_id", "permission_id")
      SELECT v_role_id, p."id"
      FROM "permissions" p
      WHERE p."code" = v_perm_code
      ON CONFLICT ("role_id", "permission_id") DO NOTHING;
    END LOOP;
  END IF;
END $$;

DO $$
DECLARE
  v_role_id UUID;
  v_perm_code TEXT;
  v_perm_codes TEXT[] := ARRAY['bookings:view', 'customers:view', 'customers:reveal_pii', 'refunds:view', 'refunds:create', 'reviews:view', 'support:view', 'support:create', 'support:edit', 'support:delete', 'support:approve', 'support:export', 'support:reveal_pii', 'disputes:view', 'disputes:create', 'disputes:edit', 'disputes:delete', 'disputes:approve', 'disputes:export', 'disputes:reveal_pii'];
BEGIN
  SELECT "id" INTO v_role_id FROM "roles" WHERE "name" = 'SUPPORT';
  IF v_role_id IS NOT NULL THEN
    FOREACH v_perm_code IN ARRAY v_perm_codes
    LOOP
      INSERT INTO "role_permissions" ("role_id", "permission_id")
      SELECT v_role_id, p."id"
      FROM "permissions" p
      WHERE p."code" = v_perm_code
      ON CONFLICT ("role_id", "permission_id") DO NOTHING;
    END LOOP;
  END IF;
END $$;

DO $$
DECLARE
  v_role_id UUID;
  v_perm_code TEXT;
  v_perm_codes TEXT[] := ARRAY['services:view', 'services:create', 'services:edit', 'notifications:view', 'notifications:create', 'notifications:edit', 'notifications:delete', 'notifications:approve', 'notifications:export', 'notifications:reveal_pii', 'banners:view', 'banners:create', 'banners:edit', 'banners:delete', 'banners:approve', 'banners:export', 'banners:reveal_pii', 'app_config:view', 'app_config:create', 'app_config:edit', 'app_config:delete', 'app_config:approve', 'app_config:export', 'app_config:reveal_pii', 'services:manage', 'config:manage'];
BEGIN
  SELECT "id" INTO v_role_id FROM "roles" WHERE "name" = 'CONTENT';
  IF v_role_id IS NOT NULL THEN
    FOREACH v_perm_code IN ARRAY v_perm_codes
    LOOP
      INSERT INTO "role_permissions" ("role_id", "permission_id")
      SELECT v_role_id, p."id"
      FROM "permissions" p
      WHERE p."code" = v_perm_code
      ON CONFLICT ("role_id", "permission_id") DO NOTHING;
    END LOOP;
  END IF;
END $$;

