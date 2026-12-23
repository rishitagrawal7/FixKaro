# Public Launch Roadmap (23 Dec 2026 → 31 Mar 2027)

> **Linked repo docs:** [`FOUNDER_CRITICAL_PATH.md`](../pilot-ops/FOUNDER_CRITICAL_PATH.md) · [`FOUNDER_STEP_BY_STEP.md`](../pilot-ops/FOUNDER_STEP_BY_STEP.md) · [`GWALIOR_LAUNCH_PLAN.md`](../GWALIOR_LAUNCH_PLAN.md) · [`PILOT_POLICIES.md`](../pilot-ops/PILOT_POLICIES.md)

---

## 1. Dependency-Ordered Timeline

| Phase & Dates | Milestone | Owner | Lead Time | Critical Path? |
|---|---|---|---|---|
| **P0: Dec 23 – Jan 05** | Keystore (`make_keystore.ps1`), Restricted Maps Key, Firebase Worker `google-services.json`, `DATA_ENCRYPTION_KEY`, Lightsail Mumbai + HTTPS, DLT PE registration | Founder | ~1–2 weeks | **YES** |
| **P1: Jan 06 – Jan 20** | Founder approves `PILOT_POLICIES.md` (P1–P12), resolves `[[FILL]]` items, CA/Lawyer review (`LEGAL_COMPLIANCE_CHECKLIST.md`), Truecaller 6 credentials | Founder + CA/Lawyer | ~2 weeks | **YES** |
| **P2: Jan 21 – Feb 07** | Recruit & KYC-verify 14–20 Gwalior workers; run `REAL_PHONE_TEST_PLAN.md` + `go_nogo.ps1`; Gwalior Invite-Only Soft Launch (cash-only) | Founder + Ops | ~2–3 weeks | **YES** |
| **P3: Feb 01 – Mar 01** | Play Console Closed Test (12+ testers × 14 consecutive days for both Customer & Worker apps) | Founder | **14+ days** + review (`UNVERIFIED`) | **YES** (if Personal Play account) |
| **P4: Mar 02 – Mar 16** | Production Access approval + fix `docs/PILOT_REMAINING.md` P1/P2 items (payout batch, GST order, SMS daily cap) + Razorpay live KYC (if turning online ON) | Founder + Eng + CA | ~2 weeks | **YES** |
| **P5: Mar 17 – Mar 31** | Staged Rollout (10–20% → 50% → 100% public Gwalior launch) | Founder + Ops | 2 weeks | **YES** |

---

## 2. Public Launch Readiness % Model (Founder-Auditable Estimate)

| Blocker | Weight | Current % | What Moves It to 100% |
|---|---|---|---|
| **Core App & Backend Code** | 25% | 90% | Fix `PILOT_REMAINING.md` P1/P2 items (payout batch, GST order, SMS cap) & `T36–T37` |
| **Infra, Keys & Security** | 15% | 30% | Lightsail Mumbai live, `DATA_ENCRYPTION_KEY`, keystore + backups, Maps/Firebase/Truecaller keys |
| **Play Store Production** | 15% | 5% | Personal/Org account verified + 12×14d closed test + Production access approved |
| **Legal, Tax & `[[FILL]]` Docs** | 15% | 15% | Entity/GST/CA answers, DPDP gaps fixed, zero `[[FILL]]`, public privacy/deletion URLs live |
| **SMS OTP (DLT) & Payments** | 10% | 10% | DLT PE + MSG91 templates live; cash-only validated (or Razorpay live KYC approved) |
| **Gwalior Supply & Ops** | 20% | 5% | 20–40 KYC-approved workers across 4 trades + 72h/Week-4 soft launch metrics passed |
| **Total Weighted** | **100%** | **~32%** | *(Baseline ~29% + completed ops/policy docs)* |

---

## 3. Founder-Only Tasks (No Engineering Delegation Possible)

1. Create Release Keystore + 2 offline backups (`FOUNDER_STEP_BY_STEP.md` §1).
2. Register Play Console ($25 + Gov ID), Firebase Worker app, Maps restriction/budget, Truecaller 6 credentials (§2–4, §7).
3. Spin up AWS Lightsail Mumbai + domain + HTTPS + `DATA_ENCRYPTION_KEY` (§5–6).
4. Register TRAI DLT Principal Entity (₹5,900) + MSG91 binding (`LOGIN_FALLBACK_OPTIONS.md`).
5. Sign off `PILOT_POLICIES.md` P1–P12, supply entity/Grievance Officer info, and get CA/Lawyer sign-off.
6. Recruit, meet, and KYC-approve the first 14–20 Gwalior workers in person.
