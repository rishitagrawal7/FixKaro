# Google Play Production Plan (target public launch: 31 Mar 2027)

> Play Console Help seen **2026-12-24**. `[[VERIFY: what, where]]` = not confirmed. Dates are targets, not promises.

## 1. Account type
- **Personal account created after 13 Nov 2023:** closed test with at least 12 testers opted in continuously for at least 14 days, per app, before production access ([source](https://support.google.com/googleplay/android-developer/answer/14151465)).
- That rule is stated for personal accounts only, so organisation accounts are outside it (same source).
- US$25 one-time fee, no prepaid cards, government ID may be required, age 18+ ([source](https://support.google.com/googleplay/android-developer/answer/6112435)).
- [[VERIFY: whether dropping below the tester minimum restarts the count, Play Console Help 14151465]]. Invite spare testers.
- Customer and worker apps each need this; the admin app stays off Play.

## 2. Schedule (targets)

| Window | Milestone | Actions |
|---|---|---|
| Now - 15 Jan 2027 | Account, keystore, internal testing | Pay fee, verify ID, make the upload keystore, upload internal AABs, add Play signing SHA-1 to Maps, Firebase, Truecaller |
| 15 Feb - 1 Mar 2027 | Closed test (14 days) | Data Safety, content rating, permission declarations; testers opt in on Android; ship fixes on the same track. [[VERIFY: first review time, Play Console]] |
| 2 - 9 Mar 2027 | Apply for production access | Review usually takes seven days or less ([source](https://support.google.com/googleplay/android-developer/answer/14151465)) |
| 10 - 30 Mar 2027 | Production review and release | Final AABs, live privacy and deletion URLs with no `[[FILL]]` |
| 31 Mar 2027 | Public launch | Announce |

**No staged rollout on the first release:** staged rollouts work only for app updates, not first publication ([source](https://support.google.com/googleplay/android-developer/answer/6346149)). The first release reaches everyone in the chosen countries. Limit early demand with invites and serviceable pincodes; use staged rollout for later updates.

[[VERIFY: foreground location video requirements, Play Console declaration form]]
