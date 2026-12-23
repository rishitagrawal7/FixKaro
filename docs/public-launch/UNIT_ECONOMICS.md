# Unit Economics & Policy Assumptions

> **Rule:** Policy defaults come from [`docs/pilot-ops/PILOT_POLICIES.md`](../pilot-ops/PILOT_POLICIES.md). All business/volume assumptions in [`UNIT_ECONOMICS_TEMPLATE.csv`](./UNIT_ECONOMICS_TEMPLATE.csv) are **`[[FILL]]`** for the founder (no fake numbers presented as real).

---

## 1. Per-Booking Unit Economics Formula (`PILOT_POLICIES.md` P9–P11)

- **Customer Total:** `Service Price − Coupon + GST` (rounded to nearest `₹1` for cash per `P10`).
  - *Code today (`P9`):* `gstPercent = 18` added **before** coupon (`PJ-27`). *Recommended if unregistered (`P9`):* `gstPercent = 0` (confirm with CA).
- **Platform Gross Commission:** `20% × Service Price` (`GWALIOR_LAUNCH_PLAN.md:14`).
- **Worker Payout:** `80% × Service Price + Travel Credit` (code today: flat **₹49.60** on *every* job per `P11`; recommended default: **₹0** on jobs `<= ₹299`).
- **Variable Platform Costs per Booking (`[[FILL]]` by founder):**
  1. Travel credit subsidy (`₹49.60` if flat, or `₹0` on `<= ₹299` after code fix).
  2. Promo coupon cost (e.g., `GWALIOR50`).
  3. SMS OTP cost (~2–4 SMS/booking × `₹0.18–₹0.25` + 18% GST per `LOGIN_FALLBACK_OPTIONS.md`).
  4. Expected cancellation/no-show reserve (`P2: ₹50`, `P3: ₹100`, `P4: ₹150`, `P5: ₹50 coupon` × historical rate).
  5. Cash-collection / support allocation (`[[FILL]]`).
- **Net Contribution per Booking:** `Gross Commission − Travel Credit − Coupon − SMS − Cancel/No-Show Reserve − Support/PG Cost`.
  - **Loss warning (`P11`):** On `₹199` jobs (`20% = ₹39.80`), paying flat `₹49.60` travel credit loses **-₹9.80** *before* coupons, SMS, or cancellations. Enforce `P11` (`>= ₹249` min order, travel credit only `> ₹299`).
