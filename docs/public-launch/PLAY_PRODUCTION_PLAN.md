# Google Play Store Production Plan (Target Public Launch: 31 Mar 2027)

> **Rule:** Play Console rules cite Google Play Console Help (**2026-12-23**); internal/review buffers marked **`UNVERIFIED`** where Google does not publish a fixed SLA.
> **Linked repo docs:** [`docs/PLAY_STORE_CHECKLIST.md`](../PLAY_STORE_CHECKLIST.md) · [`docs/playstore/LISTING_TEXT.md`](../playstore/LISTING_TEXT.md) · [`docs/playstore/DATA_SAFETY_ANSWERS.md`](../playstore/DATA_SAFETY_ANSWERS.md) · [`docs/playstore/PERMISSIONS_JUSTIFICATION.md`](../playstore/PERMISSIONS_JUSTIFICATION.md) · [`docs/playstore/CONTENT_RATING_NOTES.md`](../playstore/CONTENT_RATING_NOTES.md)

---

## 1. Account Type Check: Personal vs. Organization (`VERIFIED`)

Per Google Play Console Help (`https://support.google.com/googleplay/android-developer/`, accessed 2026-12-23):
- **New Personal Developer Accounts (created on or after 13 Nov 2023):** Must run a **Closed Test** with at least **12 testers continuously opted in for at least 14 consecutive days** *per new app* before **Production** access unlocks (`VERIFIED`). Simply inviting emails does not count; testers must opt in via an Android device, and dropping below 12 resets/stalls progress.
- **Organization (Business) Accounts & Personal Accounts created before 13 Nov 2023:** **Exempt** from the 12-tester × 14-day closed test requirement (`VERIFIED`).
- **FixKaro Impact:** If the founder registers a **new Personal account** (US$25 one-time fee, no prepaid cards, gov ID verification), both `in.fixkaro.customer` and `in.fixkaro.worker` must each clear 12 testers × 14 days (invite **15–20 testers** as a drop-off buffer). `in.fixkaro.admin` stays internal APK only (`RELEASE_KEYSTORE.md:59-60`).

---

## 2. Backward Schedule to Target Public Date (**31 Mar 2027**)

| Window | Milestone | Exact Actions |
|---|---|---|
| **23 Dec 2026 – 15 Jan 2027** | Account, Keystore & Internal Testing | Pay $25, verify ID, create `fixkaro-upload.jks`, upload Internal AABs, copy **Play App Signing SHA-1** to Maps, Firebase, Truecaller #3/#6 (`FOUNDER_STEP_BY_STEP.md` §1–4, §7). |
| **01 Feb – 14 Feb 2027** | Closed Test Setup & Initial Review | Upload release AABs to **Closed testing** track; complete Data Safety, Content Rating, and Foreground Service `<= 60s` video (`PLAY_STORE_CHECKLIST.md:21-31`); invite **15–20 testers**. Initial review time: `UNVERIFIED` (typically hours to 7+ days). |
| **15 Feb – 01 Mar 2027** *(14 consecutive days)* | **12-Tester × 14-Day Closed Test** | Day 1: Verify ≥12 testers opted in on Android. Days 2–13: Ship bugfixes without pausing track. Day 14 (01 Mar): Counter reaches 14 consecutive days (`VERIFIED` rule, accessed 2026-12-23). |
| **02 Mar – 09 Mar 2027** | Production Access Application | Submit Production Access questionnaire (testing process, feedback, fixes). Review duration: `UNVERIFIED` (typically `<= 7 days`). |
| **10 Mar – 16 Mar 2027** | Production Review & Policy URLs | Submit final Production AABs + confirm live `PRIVACY_POLICY.md` / `DATA_DELETION.md` URLs (zero `[[FILL]]`). |
| **17 Mar – 23 Mar 2027** | **Staged Rollout — Stage 1 (10%–20%)** | Use Play Console **Staged Rollout** (`VERIFIED` feature, accessed 2026-12-23) for Gwalior cohort; watch Crashlytics / Android Vitals 72h. |
| **24 Mar – 30 Mar 2027** | **Staged Rollout — Stage 2 (50%)** | Expand to 50% if crash-free & OTP/cash metrics hold. |
| **31 Mar 2027** | **Public Launch (100% Rollout)** | Promote staged rollout to **100%** in India. |
