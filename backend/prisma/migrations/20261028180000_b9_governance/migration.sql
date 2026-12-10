-- B9 GOVERNANCE & SECURITY: additive migration (--create-only, never applied to live DB)
-- Models: AdminSession, AdminLoginHistory, AdminIpAllowlist, ApprovalRequest, PiiRevealLog, AdminTotp

CREATE TABLE IF NOT EXISTS "admin_sessions" (
  "id"            UUID NOT NULL DEFAULT gen_random_uuid(),
  "admin_user_id" VARCHAR(255) NOT NULL,
  "admin_name"    VARCHAR(150) NOT NULL,
  "admin_role"    VARCHAR(50)  NOT NULL,
  "ip_address"    VARCHAR(50)  NOT NULL,
  "user_agent"    VARCHAR(500),
  "is_active"     BOOLEAN      NOT NULL DEFAULT true,
  "last_seen_at"  TIMESTAMPTZ  NOT NULL DEFAULT now(),
  "created_at"    TIMESTAMPTZ  NOT NULL DEFAULT now(),
  "expires_at"    TIMESTAMPTZ  NOT NULL,
  CONSTRAINT "admin_sessions_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "admin_sessions_admin_user_id_is_active_idx" ON "admin_sessions"("admin_user_id", "is_active");
CREATE INDEX IF NOT EXISTS "admin_sessions_is_active_idx" ON "admin_sessions"("is_active");

CREATE TABLE IF NOT EXISTS "admin_login_history" (
  "id"            UUID NOT NULL DEFAULT gen_random_uuid(),
  "admin_user_id" VARCHAR(255) NOT NULL,
  "admin_name"    VARCHAR(150) NOT NULL,
  "ip_address"    VARCHAR(50)  NOT NULL,
  "user_agent"    VARCHAR(500),
  "success"       BOOLEAN      NOT NULL,
  "fail_reason"   VARCHAR(200),
  "created_at"    TIMESTAMPTZ  NOT NULL DEFAULT now(),
  CONSTRAINT "admin_login_history_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "admin_login_history_admin_user_id_idx" ON "admin_login_history"("admin_user_id");
CREATE INDEX IF NOT EXISTS "admin_login_history_created_at_idx" ON "admin_login_history"("created_at");

CREATE TABLE IF NOT EXISTS "admin_ip_allowlist" (
  "id"            UUID NOT NULL DEFAULT gen_random_uuid(),
  "cidr"          VARCHAR(50)  NOT NULL,
  "label"         VARCHAR(100) NOT NULL,
  "is_active"     BOOLEAN      NOT NULL DEFAULT true,
  "created_by_id" VARCHAR(255),
  "created_at"    TIMESTAMPTZ  NOT NULL DEFAULT now(),
  CONSTRAINT "admin_ip_allowlist_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "admin_ip_allowlist_is_active_idx" ON "admin_ip_allowlist"("is_active");

CREATE TABLE IF NOT EXISTS "approval_requests" (
  "id"                UUID NOT NULL DEFAULT gen_random_uuid(),
  "module"            VARCHAR(80)  NOT NULL,
  "action"            VARCHAR(80)  NOT NULL,
  "entity_id"         VARCHAR(255),
  "payload"           JSONB        NOT NULL,
  "requested_by_id"   VARCHAR(255) NOT NULL,
  "requested_by_name" VARCHAR(150) NOT NULL,
  "status"            VARCHAR(30)  NOT NULL DEFAULT 'PENDING',
  "reviewed_by_id"    VARCHAR(255),
  "reviewed_by_name"  VARCHAR(150),
  "review_note"       TEXT,
  "reviewed_at"       TIMESTAMPTZ,
  "created_at"        TIMESTAMPTZ  NOT NULL DEFAULT now(),
  CONSTRAINT "approval_requests_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "approval_requests_status_idx" ON "approval_requests"("status");
CREATE INDEX IF NOT EXISTS "approval_requests_module_status_idx" ON "approval_requests"("module", "status");

CREATE TABLE IF NOT EXISTS "pii_reveal_logs" (
  "id"             UUID NOT NULL DEFAULT gen_random_uuid(),
  "admin_user_id"  VARCHAR(255) NOT NULL,
  "admin_name"     VARCHAR(150) NOT NULL,
  "target_user_id" VARCHAR(255) NOT NULL,
  "fields"         TEXT[]       NOT NULL,
  "reason"         TEXT         NOT NULL,
  "ip_address"     VARCHAR(50)  NOT NULL,
  "created_at"     TIMESTAMPTZ  NOT NULL DEFAULT now(),
  CONSTRAINT "pii_reveal_logs_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "pii_reveal_logs_admin_user_id_idx" ON "pii_reveal_logs"("admin_user_id");
CREATE INDEX IF NOT EXISTS "pii_reveal_logs_target_user_id_idx" ON "pii_reveal_logs"("target_user_id");

CREATE TABLE IF NOT EXISTS "admin_totp" (
  "id"            UUID NOT NULL DEFAULT gen_random_uuid(),
  "admin_user_id" VARCHAR(255) NOT NULL,
  "secret"        VARCHAR(500) NOT NULL,
  "is_enabled"    BOOLEAN      NOT NULL DEFAULT false,
  "verified_at"   TIMESTAMPTZ,
  "created_at"    TIMESTAMPTZ  NOT NULL DEFAULT now(),
  CONSTRAINT "admin_totp_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX IF NOT EXISTS "admin_totp_admin_user_id_key" ON "admin_totp"("admin_user_id");
