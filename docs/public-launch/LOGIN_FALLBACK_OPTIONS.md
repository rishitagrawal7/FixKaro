# Non-Truecaller Login and SMS OTP Fallback Options

> Sources seen **2026-12-24**. `[[VERIFY: what, where]]` = not confirmed; do not rely on it. Full table: [`PUBLIC_LAUNCH_FACTCHECK.md`](../pilot-ops/PUBLIC_LAUNCH_FACTCHECK.md).

## 1. Current code
- Phone OTP is the base login; Truecaller, step-up and QR web are behind flags. [[VERIFY: default of each flag, `docs/LOGIN_ARCHITECTURE.md` and Admin > App Control]]
- **Production needs MSG91** (`SMS_PROVIDER=production`, `SMS_ADAPTER=msg91`, `MSG91_*`). The `gateway` adapter is allowed **only on staging** (`backend/src/utils/production-guard.ts`).
- MSG91 is already built (`backend/src/services/sms.service.ts`).
- Open SMS cost risks (daily cap, retries, OTP attempt counter): see `docs/PILOT_REMAINING.md`; re-check before wide launch.

## 2. SMS OTP rules and cost
- [[VERIFY: whether OTP SMS needs DLT registration, TRAI TCCCPR 2018 text on trai.gov.in]]
- [[VERIFY: principal entity fee and documents, the operator DLT portal you register on]]
- [[VERIFY: telemarketer binding, sender header and template rules, same portal and MSG91 help]]
- [[VERIFY: approval time, ask the portal or MSG91 support]]

| Option | Rate (before GST) | DLT | Code |
|---|---|---|---|
| MSG91 SMS OTP | ₹0.18-₹0.25 per SMS by volume slab ([source](https://msg91.com/in/pricing/otp), seen 2026-12-24) | [[VERIFY: DLT needed, MSG91 support]] | Built |
| Other SMS gateway | [[VERIFY: rate, vendor pricing page]] | [[VERIFY: same]] | Staging only unless the production guard changes |
| WhatsApp authentication OTP | [[VERIFY: India authentication rate, rate card files on developers.facebook.com WhatsApp pricing page]] + [[VERIFY: provider fee, chosen provider]] | [[VERIFY: DLT not needed, Meta and provider docs]] | Not built |

Meta's pricing page says to move WhatsApp billing to INR by 31 Dec 2026 ([source](https://developers.facebook.com/documentation/business-messaging/whatsapp/pricing.md), seen 2026-12-24). Relevant only if you already have a WhatsApp Business account.

## 3. Order
1. Start DLT/MSG91 early: ask MSG91 support what registration is needed for OTP and follow it.
2. Then set `SMS_PROVIDER=production`, `SMS_ADAPTER=msg91`, `MSG91_*` on the server.
3. Before public launch, close the SMS items in `docs/PILOT_REMAINING.md`.
