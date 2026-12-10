# FixKaro Admin Master Spec (source of truth for all batches)

## 0. Goal
Admin panel is the control plane for Customer App, Customer Web and Worker App. Founder/staff change business rules, money, content, people and operations WITHOUT a code release. Apps read config/content from the backend; nothing business-critical is hardcoded in apps. (Screen layout code stays in apps; admin controls content, order, visibility, text, images and rules.)

## 1. Non-negotiable rules
R1 Money: integer paise, one DB transaction, append-only ledger, reversing entries (never edit/delete), idempotency keys, maker-checker above PlatformControlConfig limits. Amounts are stored on the booking at creation; new rules apply to NEW bookings only.
R2 Every write: permission check (module:action), mandatory reason for sensitive actions, AuditLog with actor NAME, old/new values, reason.
R3 Default-deny routes. Public routes only by exact path, never wildcard.
R4 Settings/content: typed + validated, versioned, draft -> publish, history, rollback, effective-from.
R5 PII (phone/email/address) masked by default; reveal and CSV export are permissioned and audited.
R6 Every list: search, filters, sort, pagination, CSV export, loading skeleton, empty state, error state with Retry. Never show "No records" on error.
R7 Frontend: all URLs via ApiConfig with $baseUrl; repositories handle ApiClient's unwrapped body['data'] (List or Map) and propagate real error text; create/edit dialogs show inline validation, backend error and loading state.
R8 Soft delete only for business records. Never hard-delete financial or audit data.
R9 Dev shortcuts (adm_console_direct_session, /dev/otp, ADMIN_DEV_SESSION) must be disabled when NODE_ENV=production, with a test.
R10 Each batch = ONE additive migration (--create-only), seeds in plain ASCII (use "Rs"), no destructive SQL, no re-creating existing objects.
R11 Do not rebuild existing working screens, extend them: Dashboard, Live Bookings, Dispatch, Tasks&Approvals, Issues&Escalations, Workers hub, Customers hub, Services hub, Settings hub+Controls, Payments&Ledger, Worker Payouts, Cash Collection, Coupons, Reviews, Notification templates, Banners, Support Inbox, Staff&Roles, Audit Logs.
R12 Postponed, do NOT build: AI Copilot, forecasting, multi-city branches, B2B, subscriptions, disaster recovery, data pipeline, SOP/knowledge base.

## 2. Roles
SUPER_ADMIN (only one who edits roles, fees, kill switches, approval limits), ADMIN, FINANCE (money only), OPS (operations/people/support), SUPPORT (tickets, customer read, refund requests), CONTENT (content/banners/notifications), plus custom roles from the permission matrix. Permissions are module:action (view, create, edit, delete, approve, export, reveal_pii).

## 3. Definition of Done for every batch
D1 scripts/smoke_admin.ts: real HTTP smoke test (OTP dev login as SUPER_ADMIN, then call every endpoint of the batch, assert 200/201 and the exact response shape the Flutter repository parses). Run at the end.
D2 Backend tests: RBAC (allowed 200 / denied 403), validation, audit row written; idempotency + race tests wherever money is involved.
D3 Flutter parsing + widget tests: loading, empty, data, error.
D4 Final reply: files changed, test counts, migration name + apply command, endpoints with roles, list of customer-app / worker-app changes needed.

## 4. Batches
B0 FOUNDATION: (a) backend registerAdminResource helper (list/get/create/update/toggle/soft-delete, pagination, search, filters, zod validation, RBAC, audit, CSV export); (b) Flutter AdminResourceScreen scaffold (columns, filters, form, row actions, all states) on a repository base that already handles $baseUrl, unwrapped data and errors; (c) permission model + role matrix wired to sidebar and route guards; (d) generic versioned setting store (draft/publish/history/rollback); (e) scripts/smoke_admin.ts; (f) migrate existing screens to the scaffold only where trivial, do not rewrite working ones.
B1 APP CONTROL PLANE: app_configs per app (CUSTOMER_APP, CUSTOMER_WEB, WORKER_APP): min_app_version + force_update, maintenance message, home sections (order, visible, title, image), support phone/WhatsApp/email, FAQs, static pages (about, terms, privacy, refund), UI strings, referral text, per-app feature toggles. Public GET /api/v1/app-config/:app (published only, ETag, short cache, exact-path public). Admin editor: draft, JSON preview, publish, rollback, history. Customer app/web/worker app: add ConfigService (fetch on launch, cache, safe defaults when offline) and wire home sections, banners, strings, support contacts, force-update gate; list screens that still hardcode content.
B2 CATALOG & PRICING: categories, services, add-ons, packages with images, description, duration, sort, visibility; per-area availability and price; peak/night/weekend price rules; GST rate; time slots + capacity; holidays/blackout dates; price history with effective-from; bulk CSV import/export; customer price quote preview.
B3 BOOKINGS COMMAND CENTER: filters (status, area, service, worker, payment mode, date, coupon); detail with timeline + money breakdown; create booking on behalf of customer; reschedule; reassign; cancel with fee rules; price adjust (approval); force status with reason; internal notes; bulk actions; SLA timers; export.
B4 WORKERS 360: edit profile; KYC review with reject reasons and re-submit; suspend/ban/reactivate with reason; tier/level; services + areas; availability; penalties/bonuses (ledger); ratings; performance stats; training/certifications; payout method verification. WORKER APP CONTROLS via app config: dispatch rules (radius, accept timeout, auto-assign, max concurrent jobs), cash-in-hand limit, onboarding steps, job offer visibility.
B5 CUSTOMERS 360: profile edit, addresses, booking history, wallet/credits adjust (approval), block/unblock, tags + segments, notes, PII mask/reveal, DPDP: consent view, data export and delete request workflow.
B6 MONEY HUB: commission rules (global, per service, per worker tier, effective-from); refunds with approvals; payout cycles (create batch -> approve -> bank-transfer CSV -> mark paid with UTR); settlements; Razorpay reconciliation view; GST invoices/credit notes; penalties/bonuses; customer wallet; daily P&L by area/service (revenue, discounts, commission, refunds, platform margin); all exports audited.
B7 SUPPORT & SAFETY: tickets with assignment, canned replies, SLA timers, escalation; disputes with resolution + compensation; SOS incidents; fraud/abuse flags; booking chat moderation; review moderation (extend).
B8 COMMUNICATIONS: broadcast campaigns to segments (customers/workers by area/tag/last booking), schedule, rate limits, opt-out respected, delivery logs, provider config (SMS/WhatsApp/push) with masked secrets, test-send.
B9 GOVERNANCE & SECURITY: custom role/permission matrix UI (SUPER_ADMIN only); TOTP 2FA (small lib allowed) for SUPER_ADMIN/ADMIN/FINANCE; session list + force logout; login history; optional IP allowlist; approvals inbox (maker-checker); config rollback; PII reveal + export log view; production-guard checklist page (dev token off, /dev/otp off, strict CORS, strong JWT secret); backup status (read-only).
B10 ANALYTICS: dashboard KPIs (today's bookings, pending assignment, cancellations, revenue, active workers, open complaints) with drill-down; funnel; cancellation reasons; worker utilization; repeat rate; margin by area/service; saved reports + CSV.
