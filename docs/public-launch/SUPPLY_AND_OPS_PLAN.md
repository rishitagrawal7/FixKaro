# Supply & Operations Plan (Gwalior 8-Week Ramp)

> **Linked repo docs:** [`docs/GWALIOR_LAUNCH_PLAN.md`](../GWALIOR_LAUNCH_PLAN.md) · [`docs/ops/WORKER_RECRUITMENT_AND_ONBOARDING.md`](../ops/WORKER_RECRUITMENT_AND_ONBOARDING.md) · [`docs/pilot-ops/WORKER_ONBOARDING_CHECKLIST.md`](../pilot-ops/WORKER_ONBOARDING_CHECKLIST.md) · [`docs/pilot-ops/PILOT_POLICIES.md`](../pilot-ops/PILOT_POLICIES.md) · [`docs/pilot-ops/SUPPORT_SOP.md`](../pilot-ops/SUPPORT_SOP.md) · [`docs/ADMIN_RUNBOOK.md`](../ADMIN_RUNBOOK.md)

---

## 1. Worker Acquisition Targets (Gwalior Pincodes `474001–474006, 474009, 474011`)

| Trade Category | Soft Launch Target (Weeks 1–2) | Public Launch Target (Week 8) | Primary Sourcing Channels (`GWALIOR_LAUNCH_PLAN.md:32`) |
|---|---|---|---|
| **AC & Cooling** | 4–6 | 12–15 | Hardware/spare-parts shops, ITI Gwalior, local AC repair WhatsApp groups |
| **Plumbing** | 4–6 | 10–12 | Sanitaryware/pipe markets (Lashkar/Morar), contractor referrals |
| **Electrical** | 3–5 | 10–12 | Electrical supply shops, licensed wiremen networks |
| **Appliance Repair** | 3–5 | 8–10 | Multi-brand service centres, ITI electronics batches |
| **Total Active Approved** | **14–22** *(20 pilot target)* | **40–49** | **₹0 joining fee** (`WORKER_RECRUITMENT_AND_ONBOARDING.md:7`) |

---

## 2. Onboarding Funnel, Quality Scoring & Suspension Rules
1. **Funnel:** Pitch (5 min) → In-person ID & smartphone check → Install Worker app + upload KYC (`WORKER_ONBOARDING_CHECKLIST.md`) → 45-min Hindi group training (`WORKER_TRAINING_HI.md`) → Admin KYC approval (`ADMIN_RUNBOOK.md:65-68`) → 1 supervised test job + T25 alert check (`:42-45`).
2. **Quality Scoring:** Track completion %, on-time arrival (>20m late logged), average rating (target **≥ 4.2**), and complaints. Call every customer who rates `<= 3` (`PILOT_WEEK1_OPS.md:29`).
3. **Suspension / Ban Rules (consistent with `PILOT_POLICIES.md` P5):**
   - **Temporary Hold:** Cash-in-hand hits **₹5,000** (`ADMIN_RUNBOOK.md:71`) or open dispute (`:92`).
   - **No-Show Rule (`PILOT_POLICIES.md` P5):** **No money penalty**; 1st time = recorded warning; 2nd time = **7 days** off the pool.
   - **Immediate Suspend / Ban:** P0 safety/harassment incident, off-platform bypass (`TERMS.md:48`), or fraudulent KYC.

---

## 3. Customer Support Staffing & 8-Week Ops Calendar
- **Hours & Staffing:** **09:00–20:00 IST** (`ADMIN_RUNBOOK.md:90`), Founder on-call 24×7 for P0 SOS (`<= 2m`); Weeks 1–4 = Founder + 1 part-time Ops; Weeks 5–8 = 1 dedicated Ops/Support lead + Founder escalations.
- **W1–W2 (Infra + KYC):** `08:30` check, `11:00/17:00` KYC, `20:30` cash close; 14+ workers approved; 10–15 friends/family test jobs (`GWALIOR_LAUNCH_PLAN.md:48`).
- **W3–W4 (Soft Launch):** 30-min dispatch checks + same-day customer calls; target 50 customers, completion `>= 85%`, `0` unexplained rupees.
- **W5–W6 (Closed Test + Supply):** Recruit in slow pincodes (>2h wait) + weekly `./restore-test.sh`; 12+ Play testers active 14 days.
- **W7–W8 (Staged Rollout → Public):** Full Ops SOP + society QR/WhatsApp campaigns; 40+ workers across 4 trades.
