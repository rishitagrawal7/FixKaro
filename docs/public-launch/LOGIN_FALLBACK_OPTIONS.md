# Non-Truecaller Login & SMS OTP Fallback Options

> **Rule:** External facts cite source + access date (**2026-12-23**); unconfirmed approval times or provider rules are marked **`UNVERIFIED`**.
> **Linked repo docs:** [`docs/LOGIN_ARCHITECTURE.md`](../LOGIN_ARCHITECTURE.md) · [`docs/TRUECALLER_SETUP.md`](../TRUECALLER_SETUP.md) · [`docs/PILOT_REMAINING.md`](../PILOT_REMAINING.md)

---

## 1. Effect on Existing Provider Architecture (`VERIFIED` from Code)
- **Phone + OTP is always ON** (`/api/v1/auth/*`, `/api/v1/worker/auth/*`); Truecaller (`login_truecaller_enabled`), Step-Up (`login_step_up_enabled`), and QR Web (`login_qr_web_enabled`) are **flags OFF by default** (`docs/LOGIN_ARCHITECTURE.md:3-14`).
- **Production guard (`backend/src/utils/production-guard.ts:94-103`):** Refuses boot unless `SMS_PROVIDER=production` and `SMS_ADAPTER=msg91` (with `MSG91_*` env vars) or custom `SMS_GATEWAY_URL` + `SMS_API_KEY`.
- **MSG91 already implemented (`backend/src/services/sms.service.ts:115-156`):** Calls `POST https://control.msg91.com/api/v5/flow` with `authkey`.
- **Open SMS cost risks (`docs/PILOT_REMAINING.md:25-28`):** No daily per-phone SMS cap (720/day possible), timeout retries up to 3 paid SMS per login, and racy OTP attempt counter (`P2`). Fix before wide public scale.

---

## 2. India SMS OTP: TRAI DLT Registration & Costs (`VERIFIED`)

Under TRAI TCCCPR 2018, **all commercial OTP SMS in India require DLT registration** (`https://trueconnect.jio.com` / `airtel.in` / `vilpower.in`, accessed 2026-12-23):
1. **Principal Entity (PE) Registration:** Register once on **any one** operator portal (syncs across all operators).
   - **Fee:** **₹5,000 + 18% GST = ₹5,900** (`VERIFIED`, accessed 2026-12-23).
   - **Docs needed:** Business PAN, Business Address Proof (GST / Incorporation / Shop Act / Trade License), Letter of Authorization (LoA), Signatory ID (Aadhaar/PAN/DL).
2. **PE–TM Chain Binding:** Bind your SMS provider's Telemarketer ID inside the DLT portal (`VERIFIED`, accessed 2026-12-23).
3. **Header (Sender ID) & Content Template:** Apply for 6-alphabet brand header + OTP template with `{#var#}` (`VERIFIED`, accessed 2026-12-23).
4. **Approval lead time:** **`UNVERIFIED`** exact SLA on official portal (`docs/GWALIOR_LAUNCH_PLAN.md:23-24` notes ~1 week).

### SMS & WhatsApp OTP Cost Comparison (`VERIFIED` as of 2026-12-23)

| Option | Published Rate (excl. 18% GST) | DLT Required? | Repo Code Status |
|---|---|---|---|
| **MSG91 SMS OTP** | **₹0.18–₹0.25 / SMS** depending on wallet volume slab (`https://msg91.com/`, 2026-12-23) | **Yes** (₹5,900 PE fee) | **Already built** (`Msg91SmsProvider`, `sms.service.ts:115`) |
| **Generic HTTP SMS Gateway** (2Factor / Fast2SMS / Kaleyra) | `UNVERIFIED` per-vendor slab | **Yes** | `SMS_ADAPTER=gateway` (staging-only unless guard adjusted, `production-guard.ts:96`) |
| **Meta WhatsApp Authentication OTP** | **₹0.115 / delivered message** (Meta India domestic rate, 2026-12-23) + BSP fee (`UNVERIFIED`) | **No DLT** (uses Meta Business verification + WABA template) | **Not built** (would need new `SmsProvider` / WhatsApp channel) |

---

## 3. Recommended Order & Founder Action Checklist

1. **Immediately:** Register **Principal Entity** on **Jio TrueConnect** or **Airtel DLT** using business PAN + Shop Act/Udyam/GST proof (₹5,900).
2. **Upon PE approval:** Create MSG91 account → bind Telemarketer ID → register 6-char Header + login/step-up OTP templates → set `SMS_PROVIDER=production`, `SMS_ADAPTER=msg91`, and `MSG91_*` in server env.
3. **Before Public Launch:** Fix `docs/PILOT_REMAINING.md` #7–#9 (daily SMS cap, retry removal, atomic OTP attempt counter), and evaluate WhatsApp OTP fallback (`₹0.115/msg`) only if DLT delivery drops.
