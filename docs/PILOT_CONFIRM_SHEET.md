# Gwalior pilot: confirm sheet

Tick ☑ if a value is right. If not, write the new value in **Change to**, then edit
`backend/prisma/pilot_config.json` (the **only** file the seed reads) and re-run the seed:

```powershell
cd backend; npx tsx prisma/seed_gwalior_pilot.ts --dry-run   # prints every value; writes nothing
```

The seed refuses a missing file, a missing section or a bad value (duplicate pincode, fractional paise,
commission over 50%, radius under 50 m, …). Money is in **paise**: ₹599 = `59900`.
Values from 2026-12-13, branch `pilot-ready`.

## 1. Service prices (`services`)

**GST is not in these prices and is added at checkout: 18% on every seeded service** (the database default,
`taxRateBasisPoints = 1800`), so ₹599 is charged as ₹706.82. Change the rate per service in admin **Service
Catalog**. Do not charge GST before you have a GSTIN (`CA_QUESTIONS.md`). (Corrected 14 Dec 2026: this sheet
earlier said 0.)

| Category | Service | Price | Duration | OK | Change to |
|---|---|---|---|---|---|
| AC | AC Foam-Jet Service | ₹599 | 60 min | ☐ | |
| AC | AC Gas Refill & Leak Check | ₹2,499 | 90 min | ☐ | |
| Plumbing | Tap & Mixer Repair | ₹199 | 45 min | ☐ | |
| Plumbing | Washbasin & Sink Unblocking | ₹299 | 45 min | ☐ | |
| Electrical | Ceiling Fan Installation / Repair | ₹249 | 45 min | ☐ | |
| Electrical | MCB & Switchboard Repair | ₹199 | 45 min | ☐ | |
| Appliance | RO Water Purifier Service | ₹449 | 60 min | ☐ | |
| Appliance | Washing Machine Checkup | ₹349 | 60 min | ☐ | |

Prices changed later in the admin **Service Catalog** take effect at once. Re-running the seed resets the
eight services above to this file, so update the file too.

## 2. Pincodes and express zones (`pincodes`)

| Pincode | Area | Express (same-day, +₹100) | OK | Change to |
|---|---|---|---|---|
| 474001 | Lashkar / Phool Bagh | Yes | ☐ | |
| 474002 | City Centre / Patel Nagar | Yes | ☐ | |
| 474003 | Morar | Yes | ☐ | |
| 474004 | Thatipur | Yes | ☐ | |
| 474005 | Hazira / Birla Nagar | No | ☐ | |
| 474006 | DD Nagar / Maharajpura | No | ☐ | |
| 474009 | Bahodapur | No | ☐ | |
| 474011 | Jhansi Road / University Road | Yes | ☐ | |

Pincodes you remove from the file are **not** switched off by the seed. Switch them off in admin
(**Checkout & Booking Rules** / service areas).

## 3. Fees, commission and limits (`platformControls`)

| Setting | Value | What it does | OK | Change to |
|---|---|---|---|---|
| Commission | **20%** → worker share **80%** | Platform's cut of the job subtotal when the job completes; the worker app shows the same rate | ☐ | |
| Platform fee | ₹49 | **Recorded on the booking but NOT added to what the customer pays** (earlier this sheet said it was). Decide with your CA whether to charge it; charging it needs a code change | ☐ | |
| Express fee | ₹100 | Added to express bookings in express pincodes | ☐ | |
| Cancellation fee | ₹99 | Kept from the refund only if the customer cancels **after the worker is on the way**; free before that | ☐ | |
| Cash-in-hand limit | ₹5,000 | A worker holding this much unsettled cash cannot accept new jobs until they settle; admin "cash over limit" alerts use the same value. Change it later in admin **App Control Panel** (platform controls), **not** the Money Hub settings field of the same name, which the job block does not read | ☐ | |
| Refund approval limit | ₹2,000 | Refunds above this need a senior admin's approval | ☐ | |

## 4. Worker rules (`businessRules`)

| Setting | Value | What it does | OK | Change to |
|---|---|---|---|---|
| Arrival radius | 300 m | "Arrived" only works within this distance of the customer's address | ☐ | |
| Poor-GPS threshold | 150 m | A GPS fix less accurate than this asks the worker to retry | ☐ | |
| Travel allowance | ₹8 / km | Added to the worker's earning | ☐ | |
| Minimum payout | ₹500 | Smallest payout a worker can request | ☐ | |
| Payout requests per day | 3 | Per worker | ☐ | |

## 5. Launch coupon (`coupon`)

| Code | Offer | Min order | Limit | OK | Change to |
|---|---|---|---|---|---|
| GWALIOR50 | Flat ₹50 off | ₹299 | 1 per customer, first order only | ☐ | |

## 6. Outside this file (check in admin after seeding)

- **Admin account:** from env `PILOT_ADMIN_PHONE` / `PILOT_ADMIN_PASSWORD` (min 10 characters), never from the file.
- **Kill switches** (bookings, cash on delivery, coupons, worker sign-up, maintenance mode) are in admin
  **App Control Panel**, all ON by default.
- Admin edits made after seeding win until the seed runs again. Re-run the seed only when you mean to
  reset these values to the file.
