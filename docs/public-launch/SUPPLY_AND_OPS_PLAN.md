# Supply and Operations Plan (Gwalior)

> Worker targets and staffing are plans, not facts. `[[VERIFY: what, where]]` = founder must confirm.
> Related: `docs/GWALIOR_LAUNCH_PLAN.md`, `docs/pilot-ops/WORKER_ONBOARDING_CHECKLIST.md`, `PILOT_POLICIES.md`, `SUPPORT_SOP.md`.

## 1. Worker targets
Pilot pincodes: 474001-474006, 474009, 474011 (`backend/prisma/pilot_config.json`, seen 2026-12-24).

| Trade | Soft launch | Public launch | Where to find workers |
|---|---|---|---|
| AC and cooling | [[VERIFY: count, founder]] | [[VERIFY: count, founder]] | Spare-parts shops, ITI Gwalior, AC repair groups |
| Plumbing | [[VERIFY: count, founder]] | [[VERIFY: count, founder]] | Sanitaryware markets (Lashkar, Morar), contractors |
| Electrical | [[VERIFY: count, founder]] | [[VERIFY: count, founder]] | Electrical shops, wiremen |
| Appliance repair | [[VERIFY: count, founder]] | [[VERIFY: count, founder]] | Service centres, ITI batches |

[[VERIFY: joining fee for workers, founder]]

## 2. Onboarding, quality, suspension
1. Pitch, in-person ID and phone check, worker app + KYC, Hindi training, admin KYC approval, one supervised job and alert test.
2. Track completion, lateness, rating and complaints. [[VERIFY: target rating and low-rating follow-up rule, founder]]
3. Cash-in-hand hold at ₹5,000 (`backend/prisma/pilot_config.json`, seen 2026-12-24); also hold on an open dispute.
4. [[VERIFY: worker no-show penalty, founder, `PILOT_POLICIES.md` P5; confirm the app enforces it]]
5. Immediate suspension for safety or harassment incidents, off-platform bypass, or fake KYC.

## 3. Support and calendar
- [[VERIFY: support hours, on-call rule and ops staffing, founder]]
- Infra and KYC first, then a soft launch with friends and family, then closed test and recruiting, then public release.
- [[VERIFY: weekly customer, worker and completion targets, founder]]
- Weekly `deploy/staging/restore-test.sh`; keep the Play testers opted in for the whole closed test.
