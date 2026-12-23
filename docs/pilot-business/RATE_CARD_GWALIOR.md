# Gwalior Pilot Rate Card & Unit-Economics Benchmark

> **Rule:** Every external benchmark cites its source URL + access date (**2026-12-24**); anything not confirmed from an opened source is marked **`UNVERIFIED`**. No real FixKaro rates are invented here.
> **Policy baseline:** [`docs/pilot-ops/PILOT_POLICIES.md`](../pilot-ops/PILOT_POLICIES.md) (`P9` GST, `P10` rounding, `P11` ₹249 min order & ₹49.60 flat travel credit).

---

## 1. Market Benchmark: Urban Company vs. Tier-2 Local Rates

| Category | Urban Company listed price, other cities (INR) | MP (Tier-2) listed price (INR) | Status |
|---|---|---|---|
| **Electrician** | Mumbai [E2]: consultation ₹49; switch from ₹79; fan from ₹99; MCB switch from ₹149 | Indore [E1]: consultation ₹49; switch from ₹49; fan from ₹89; MCB/fuse from ₹119 | VERIFIED |
| **Plumber** | Chennai [P1]: tap repair from ₹129; drain blockage from ₹199; wash basin blockage ₹249. Visit charge: UNVERIFIED | UNVERIFIED | VERIFIED (UC only) |
| **AC Service / Repair** | Kolkata [A1]: foam-jet from ₹625 (₹575 each for 2); repair from ₹315; gas refill ₹2,800. Separate window / split prices: UNVERIFIED | UNVERIFIED | VERIFIED (UC only) |
| **Carpenter** | UNVERIFIED | Indore [C1]: cupboard repair from ₹79; drawer from ₹49; door lock / latch from ₹89. Visit charge and daily wage: UNVERIFIED | VERIFIED (Indore) |
| **Home Cleaning** | Bangalore [H1]: unfurnished apartment from ₹3,199; furnished from ₹3,499; partial from ₹2,348. Per bathroom / kitchen / BHK: UNVERIFIED | UNVERIFIED | VERIFIED (UC only) |
| **RO / Water Purifier** | Delhi NCR [R1]: repair check-up ₹299; wall install ₹499; under-counter ₹649; full filter replacement ₹4,199. Membrane: UNVERIFIED | UNVERIFIED | VERIFIED (UC only) |
| **Appliance Repair** | UNVERIFIED | Indore [W1]: washing machine check-up from ₹199. Fridge and microwave: UNVERIFIED | VERIFIED (washing machine only) |

**Gwalior price for any service: UNVERIFIED.** No Gwalior page was opened.

### Sources (opened 2026-12-24 with an automated page reader; open the link again before using a number)

| Ref | URL | Line on the page | Status |
|---|---|---|---|
| E1 | https://www.urbancompany.com/indore-electricians | "Starts at ₹89" (ceiling fan installation) | VERIFIED |
| E2 | https://urbancompany.com/mumbai-electricians-chedda-nagar | "Starts at ₹99" (ceiling fan replace/install) | VERIFIED |
| P1 | https://www.urbancompany.com/chennai-plumbers-cit-colony-mylapore | "Starts at ₹129" (tap repair) | VERIFIED |
| A1 | https://www.urbancompany.com/kolkata-ac-service-repair-lake-town | "Starts at ₹625" (foam-jet AC service) | VERIFIED |
| C1 | https://www.urbancompany.com/indore-carpenters | "Starts at ₹89" (door locks and latches) | VERIFIED |
| H1 | https://www.urbancompany.com/bangalore-professional-home-cleaning-basavanagudi | "Starts at ₹3,199" (unfurnished apartment) | VERIFIED |
| R1 | https://www.urbancompany.com/delhi-ncr-ro-repair-rk-puram-new-delhi | "₹299" (repair check-up) | VERIFIED |
| W1 | https://www.urbancompany.com/indore-washing-machine-repair | "Starts at ₹199" (washing machine check-up) | VERIFIED |

### Earlier sources that were downgraded (the first version cited only the site name)

| Site | What the page showed on 2026-12-24 | Status |
|---|---|---|
| https://homish.in | A property marketplace; no home-service prices | UNVERIFIED, not a price source |
| https://biddaro.com | Construction software; no local trade prices | UNVERIFIED, not a price source |
| https://busybucket.in | "Fixed prices. No hidden charges." but no amounts | UNVERIFIED |
| https://solve24.in | Its own approximate all-India ranges, e.g. "Tap fix (small plumbing)" 150–400; not Indore, Bhopal or Gwalior | UNVERIFIED for MP |
| https://tricehome.com | Prices for one Coimbatore neighbourhood | UNVERIFIED for MP |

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
- **Loss Flag 2 — Coupon on small jobs:**
  - `GWALIOR50` (₹50, first order only) needs a minimum of **₹299** (`pilot_config.json`), so it cannot apply to a ₹199 or ₹249 job.
  - With it, contribution = 20% of price − ₹49.60 − ₹50. This is **negative from ₹299 up to ₹497**, zero at ₹498 and positive from ₹499.
  - Without a coupon it is negative below ₹248.
  - GST is added on top of the price, so it raises what the customer pays but does not by itself create this loss. Whether to charge it at all is a CA question (`PILOT_POLICIES.md` P9).
- **Action:** Either raise ₹199 services to **≥ ₹249** in Admin Catalog before launch or budget sub-₹299 losses explicitly as customer acquisition cost.
