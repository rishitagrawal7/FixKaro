# Public Launch Roadmap (target: 31 Mar 2027)

> Phase dates are targets. `[[VERIFY: what, where]]` = not confirmed. Open code work: [`LAUNCH_BLOCKERS_TRACKER.md`](../pilot-ops/LAUNCH_BLOCKERS_TRACKER.md).

## 1. Timeline

| Phase | Milestone | Owner | Time needed |
|---|---|---|---|
| P0: late Dec - early Jan | Keystore, restricted Maps key, Firebase worker app, encryption key, server + HTTPS, SMS registration | Founder | [[VERIFY: days, founder]] |
| P1: Jan | Approve `PILOT_POLICIES.md`, fill legal fields, CA/lawyer review, Truecaller | Founder + CA/Lawyer | [[VERIFY: CA and lawyer turnaround, ask them]] |
| P2: late Jan - early Feb | Recruit and KYC workers; phone tests; invite-only cash pilot | Founder + Ops | [[VERIFY: recruiting time, founder]] |
| P3: 15 Feb - 1 Mar | Play closed test (personal account), dates as in `PLAY_PRODUCTION_PLAN.md` | Founder | At least 14 days ([source](https://support.google.com/googleplay/android-developer/answer/14151465), seen 2026-12-24) + [[VERIFY: review time, Play Console]] |
| P4: 2 - 16 Mar | Production access; close remaining P1/P2 items; Razorpay live KYC if online payments | Founder + Eng + CA | [[VERIFY: KYC time, Razorpay support]] |
| P5: 17 - 31 Mar | Production release (no staged rollout on a first release, [source](https://support.google.com/googleplay/android-developer/answer/6346149), seen 2026-12-24) | Founder + Ops | [[VERIFY: review time, Play Console]] |

## 2. Readiness
[[VERIFY: readiness percentage, not measurable; track the open gates in `LAUNCH_BLOCKERS_TRACKER.md` instead]]

## 3. Founder-only tasks
1. Release keystore and 2 offline backups.
2. Play Console account, Firebase worker app, Maps key restriction and budget, Truecaller.
3. Server in Mumbai, domain, HTTPS, `DATA_ENCRYPTION_KEY`.
4. SMS provider and DLT registration (`LOGIN_FALLBACK_OPTIONS.md`).
5. Approve policies, give entity and grievance officer details, get CA/lawyer sign-off.
6. Meet and KYC-approve the first workers in person.
