# Review batch 6 (2026-12-24)

Read-only review against `origin/main` d8e5885. Docs only; CI not run; no backend tests; no APK built.

## Verdicts

| PR | Head | Verdict | Why |
|---|---|---|---|
| #97 `flutter-pilot-polish-b` | a916fe5 | **FIX FIRST** | G1 (inherited money bug), G2 |
| #98 `gradle-align` | 2f4d4c1 | MERGE-OK | safe wrapper bump; alone it does **not** make Flutter 3.50 builds work (H1) |

## PR #97

**G1. Carries `REVIEW_BATCH_5.md` F1.** The branch contains `flutter-contracts-2b` 6debae7 and `2c` 94a9de7. Lowering a UPI-paid bill still records no refund owed (`backend/src/controllers/bookings-command-center.controller.ts:936`, `:1050`). Fix that first. It also contains `flutter-pilot-polish` 5019add, so F2-F4 apply too.

**G2. A failed load still shows ₹0 earnings.**
`lib/features/worker/presentation/worker_earnings_view.dart` (about lines 98 and 157): with no account loaded, the big card falls back to the profile figure, which defaults to 0.
Reproduced with a failing fake server: the screen shows "Could not load your balance and payouts" and, below it, "TODAY'S NET EARNED ... ₹0".
Fix: hide the card until the first successful load, as the status grid already is. `test/pilot_polish_b_test.dart:142` does not check this card.

**G3. Other failed loads that still look empty.**
- `worker_reviews_screen.dart`: reproduced. A server error shows "0.0 | 0 total reviews | No customer reviews yet".
- Certificates, material requests and extra-work quotes: the repository returns `[]` on error and the screen shows its empty state (code reading only).
- Customer bookings list: 401 and 403 still show "No bookings" (`bookings_list_view.dart`, about line 230).
- Job lists (minor, code reading only): two refreshes can overlap at start-up and share the failure flags, so "no jobs" can flash before the error.

**Held up:** payouts screen, cash/UPI screen, chats, notifications, task details and tracking show a retry instead of empty. Payout retry keeps one key per amount; the server scopes it to the worker.

### Worker Hindi: a native speaker must check

Line numbers are in `lib/core/l10n/strings_worker.dart` unless noted.

| Line | Key | Concern |
|---|---|---|
| 1898 | `referrals.reward_unlocked` | "₹500 इनाम मिल गया" says the money was received; "unlocked" does not. Change before pilot |
| 1885 | `earnings_payout.verified_destination` | "सत्यापित खाता" claims verification; shown whenever details are missing (same in English) |
| 1920 | `gps.notification_text` | says the customer is seeing the location; English only says it is shared |
| 1923 | `sync.conflict` | "टकराव" is unclear to a partner |
| 1911 | `checklist.step_5` | "ग्राहक की सहमति" means consent, not sign-off |
| 1908 | `checklist.step_2` | "प्रेशर" mixed with Hindi; check meaning |
| 1889 | `incentives.no_expiry` | "अभी चालू" means "active now", not "no end date" |
| `strings_common.dart:1065` | `code_status_processed` | "हो गया" is vague for money |
| `strings_common.dart:1077` | `code_status_submitted` | "भेज दिया" next to "अनुरोध भेजा"; pick one |

Mixed terms: सत्यापन / जांच / मंज़ूर, सहायता / सपोर्ट, पेआउट / भुगतान.

**Still open from `COPY_FIX_BATCHES.md` (also on `main`, not caused by #97):** `strings_worker.dart` still promises "₹150 Guaranteed Visit Fee" and "₹150 Credited to Ledger", says "AUDITED" and "Form 26AS", and offers voice control. The batch gives replacement text.

### Checks

- Full Flutter suite at a916fe5: 1 failure, `test/release_readiness_test.dart` (start-up retry screen); it also fails on `main`.
- With #97's screen changes reverted, `test/pilot_polish_b_test.dart` fails 17 tests, so the tests do catch the fixes.
- gitleaks: no leaks on #97 (batch 5 covered its parents) and on the new commits. No `.env`, schema, keystore, CI or `backend/` files in the diff.

## PR #98

- Diff is one line: `android/gradle/wrapper/gradle-wrapper.properties:5`, 9.1.0 to 9.3.1.
- No signing, R8, ProGuard or key files touched. R8 ships with the Android Gradle plugin, which is unchanged, so R8 behaviour should not change.
- Fits AGP 9.0.1 (needs Gradle 9.1.0 or newer). This PC has Flutter 3.44.9, whose highest known Gradle is 9.3.1.
- **H1. Flutter 3.50 needs more than this.** [Flutter's minimums](https://docs.flutter.dev/release/breaking-changes/android-build-tool-minimum-versions) (read 2026-12-24): Gradle 9.3.1, AGP 9.1.1, Kotlin plugin 2.4.10, JDK 17. `android/settings.gradle.kts:22` has AGP 9.0.1 and `:27` Kotlin 2.3.20, so a 3.50 build should fail its version check.
- "3.50.4" is UNVERIFIED: the release notes page lists only 3.50.0.
- `.github/workflows/ci.yml:21` uses `channel: stable` with no pinned version, so CI and this PC can differ. Pin it.
- Not verified: debug or release APK build, signing, R8 output.
