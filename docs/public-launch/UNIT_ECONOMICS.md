# Unit Economics and Policy Assumptions

> Policy defaults are proposals in [`PILOT_POLICIES.md`](../pilot-ops/PILOT_POLICIES.md). Business volumes in [`UNIT_ECONOMICS_TEMPLATE.csv`](./UNIT_ECONOMICS_TEMPLATE.csv) are `[[FILL]]`. `[[VERIFY: what, where]]` = not confirmed.

## Per booking
- **Customer total:** service price - coupon + tax, rounded for cash. [[VERIFY: GST rate and whether it applies before or after the coupon, CA]]
- **Commission:** 20% of service price; worker gets the rest (`backend/prisma/pilot_config.json`, seen 2026-12-24).
- **Travel credit:** ₹49.60 per job when a per-km allowance is set (`backend/src/services/worker-earnings.service.ts`, seen 2026-12-24).
- **Variable costs:** travel credit, coupon (e.g. `GWALIOR50`), OTP SMS ([MSG91 ₹0.18-₹0.25 before GST](https://msg91.com/in/pricing/otp), seen 2026-12-24; [[VERIFY: SMS per booking, MSG91 logs in the pilot]]), cancellation reserve, support and collection cost `[[FILL]]`.
- **Net contribution** = commission - travel credit - coupon - SMS - cancellation reserve - support/payment cost.
- **Loss warning:** the cheapest service is ₹199: commission ₹39.80 minus ₹49.60 travel = **-₹9.80** before other costs. Decide a minimum order or travel-credit rule (`PILOT_POLICIES.md` P11).
