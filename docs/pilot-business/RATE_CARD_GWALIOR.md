# Gwalior Pilot Rate Card & Unit-Economics Benchmark

> **Rule:** Every external benchmark cites its source URL + access date (**2026-12-23**); anything not confirmed from an opened source is marked **`UNVERIFIED`**. No real FixKaro rates are invented here.
> **Policy baseline:** [`docs/pilot-ops/PILOT_POLICIES.md`](../pilot-ops/PILOT_POLICIES.md) (`P9` GST, `P10` rounding, `P11` ₹249 min order & ₹49.60 flat travel credit).

---

## 1. Market Benchmark: Urban Company vs. Tier-2 Local Rates

| Category | Urban Company Published Range (INR) | Tier-2 Local Range (MP / India) (INR) | Sources & Verification Status |
|---|---|---|---|
| **Electrician** | Visit/consult: ~₹49–₹199 + GST; Switch replace: ~₹89+; Fan/light install: ₹150–₹400 | Visit: ₹100–₹250; Switch/plug: ₹80–₹250; Fan install: ₹150–₹450; MCB: ₹200–₹600 | `VERIFIED` UC: `urbancompany.com` (visit ₹49/switch ₹89), `urbancompany.com` (₹99–₹199+GST), `homish.in` (₹100–₹400); Tier-2: `solve24.in`, `biddaro.com` (2026-12-23). Gwalior-exact street rate: `UNVERIFIED`. |
| **Plumber** | Visit: ~₹49–₹200; Tap repair: ₹50–₹200 (starts ~₹129); Blockage: ₹200–₹1,200+ | Visit: ₹100–₹200; Tap leak: ₹120–₹350; Basin/sink: ₹250–₹700; Flush tank: ₹250–₹600 | `VERIFIED` UC: `urbancompany.com`, `solve24.in`, `tricehome.com`; Tier-2 (Indore/Bhopal): `solve24.in` (2026-12-23). Gwalior-exact: `UNVERIFIED`. |
| **AC Service / Repair** | Window foam-jet: ~₹399–₹599; Split foam-jet: ~₹449–₹699; Diagnosis: ~₹299; Gas refill: ₹1,500–₹3,500 | Window service: ₹300–₹550; Split jet: ₹340–₹650; Chemical foam: ₹800–₹1,300; Gas refill: ₹1,200–₹2,800 | `VERIFIED` UC: `urbancompany.com`, `solve24.in`; Tier-2: `solve24.in` (notes Tier-2 rates ~10–20% below metros, 2026-12-23). |
| **Carpenter** | Visit: ~₹49–₹99; Cupboard repair: ~₹99+; Lock/hinge: ₹149–₹350 | Hinge/latch: ₹150–₹400; Door lock: ₹200–₹600; Daily wage: ₹700–₹1,200/day | `VERIFIED` UC: `urbancompany.com` (2026-12-23). Tier-2 exact Gwalior source: `UNVERIFIED` (Indore/Bhopal figures from search summary, no Gwalior-specific listing opened). |
| **Home Cleaning** | Bathroom: ₹450–₹650; Kitchen: ₹1,400–₹1,800; 1 BHK: ₹3,500–₹4,500; 2 BHK: ₹4,500–₹5,500 | `UNVERIFIED` (no Tier-2 MP published local rate card opened) | `VERIFIED` UC ranges: `homish.in`, `busybucket.in`, `urbancompany.com` (2026-12-23). Local Tier-2: `UNVERIFIED`. |
| **RO / Water Purifier** | Check-up/service: ₹199–₹399; Install: ₹349–₹599; Filter: ₹599–₹1,200+; Membrane: ₹999–₹2,000+ | `UNVERIFIED` (no Tier-2 MP published local rate card opened) | `VERIFIED` UC ranges: `urbancompany.com` search summary (2026-12-23). Local Tier-2: `UNVERIFIED`. |
| **Appliance Repair** | Washing machine / Fridge / Microwave inspection: ₹199–₹399 (labour/parts extra) | `UNVERIFIED` (no Tier-2 MP published local rate card opened) | `VERIFIED` UC inspection range (2026-12-23). Local Tier-2: `UNVERIFIED`. |

---

## 2. Founder Rate-Card Template (Empty + FAKE Worked Example)

| Service | Visit Charge (₹) | Typical Job Price (₹) | Commission % | Worker Payout (₹) | Customer Price (₹) | Minimum Order (₹) |
|---|---|---|---|---|---|---|
| *(Empty — fill)* | | | | | | |
| *(Empty — fill)* | | | | | | |
| **FAKE EXAMPLE: Split AC Foam Jet** | `₹0` *(included)* | `₹549` *(FAKE)* | `20%` *(FAKE)* | `₹439.20 + ₹49.60 travel = ₹488.80` *(FAKE)* | `₹549` *(if GST 0%)* *(FAKE)* | `₹249` (`PILOT_POLICIES.md` P11) |

---

## 3. Unit-Economics Sanity Check (`PILOT_POLICIES.md` P9 & P11)

Per [`PILOT_POLICIES.md`](../pilot-ops/PILOT_POLICIES.md) (`:129-132,149-153`):
- **Current code reality:** Worker gets `80%` of job price + **flat `₹49.60` travel credit** (`₹8/km × 6.2 km`, `worker-earnings.service.ts:15-21`) on **every** job, and `gstPercent` is `18%` (before coupon). Two existing services are priced at **₹199** (`tap repair`, `MCB repair`).
- **Loss Flag 1 — Low-Ticket Jobs (`₹199–₹249`):**
  - On a **₹199** job, 20% platform gross commission = **₹39.80**. Paying the flat **₹49.60** travel credit immediately puts platform contribution at **-₹9.80** *before* any promo coupon, SMS OTP cost, or cancellation credit (`P2: ₹50`, `P3: ₹100`, `P4: ₹150`).
- **Loss Flag 2 — Coupon + GST Stacking:**
  - If `gstPercent = 18%` (unregistered GST risk — ask CA!) or a ₹50 coupon (`GWALIOR50`) is applied, platform margin turns negative on any job below **₹299** unless travel credit is restricted to jobs **> ₹299** (`PILOT_POLICIES.md` P11 default) and minimum order is set to **₹249**.
- **Action:** Either raise ₹199 services to **≥ ₹249** in Admin Catalog before launch or budget sub-₹299 losses explicitly as customer acquisition cost.
