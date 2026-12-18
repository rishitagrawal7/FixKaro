# FixKaro Flutter UX Audit Part 2 (Previously Unverified Scope)

**Scope:** Read-only code audit in `C:\FixKaro\anti-wt` (branch `ux-audit-2` from `origin/main` `3fda1a2`) covering only the scope marked `UNVERIFIED` in `FLUTTER_UX_AUDIT.md`:
1. `lib/core/l10n/strings_customer_web.dart` parity with `strings_customer.dart` and `strings_common.dart`
2. `test/l10n_test.dart` coverage & gaps
3. `lib/features/auth/truecaller/truecaller_wiring.dart` (button states, errors, hidden on web/iOS)
4. 24 Customer secondary screens (`booking` & `profile`) and 16 Worker secondary screens (`lib/features/worker/presentation/`)

No code, tests, configs, or DBs were modified. Every finding cites exact verified `file:line`; anything not read is marked **UNVERIFIED**.

---

## 1. `strings_customer_web.dart` Parity & `l10n_test.dart` Coverage

### Key Counts & Collision Check (Verified)
- `lib/core/l10n/strings_common.dart`: `en = 378`, `hi = 378` (0 missing/extra Hindi, 0 empty, 0 placeholder mismatches).
- `lib/core/l10n/strings_customer.dart`: `en = 1092`, `hi = 1092` (0 missing/extra Hindi, 0 empty, 0 placeholder mismatches).
- `lib/core/l10n/strings_customer_web.dart`: `en = 737`, `hi = 737` (0 missing/extra Hindi, 0 empty, 0 placeholder mismatches).
- `lib/core/l10n/strings_worker.dart`: `en = 862`, `hi = 862` (0 missing/extra Hindi, 0 empty, 0 placeholder mismatches).
- **Load order & collisions:** `lib/main.dart:50-51` and `lib/customer_web_main.dart:18-19` both register `customerStrings` then `customerWebStrings` (after `commonStrings` in `lib/core/services/localization_service.dart:51`). **0 key collisions** across all 4 maps.

### Findings — L10n & `test/l10n_test.dart`
- **[P1] Hinglish in English map (`truecaller.not_available`)** — `lib/core/l10n/strings_common.dart:48`
  - **What user sees:** English-mode Android users without Truecaller see `'Truecaller app install karein ya OTP se login karein'` under the OTP button.
  - **Suggested fix:** Change `'en'` value to proper English (`'Install the Truecaller app or log in with OTP'`) and update `test/truecaller_login_test.dart:120`.
  - **Effort:** XS (5m).
- **[P1] `l10n_test.dart` never tests placeholder interpolation despite its test name** — `test/l10n_test.dart:84-93` (`switching language changes the text, and placeholders are filled`)
  - **What user sees / risk:** Only calls `tr('home')` with no `args`; `FixKaroLocalization.getString` `{name}` replacement (`lib/core/services/localization_service.dart:73-77`) is unverified by `l10n_test.dart`.
  - **Suggested fix:** Assert `tr('key_with_placeholder', {'name': 'val'})` in both English and Hindi leaves no raw `{...}`.
  - **Effort:** XS (10m).
- **[P2] Identical-to-English acronyms in Hindi** — `lib/core/l10n/strings_customer_web.dart:180,698,783` (`'GST ({gst}%)'`, `'UPI QR'`, `'60°C'`), `lib/core/l10n/strings_customer.dart:875` (`'WhatsApp: {supportWhatsappDisplay}'`). (17 web / 47 customer keys match English; remaining are pure numbers/currency/date formatters.)
  - **Suggested fix:** Confirm with copy whether to keep standard acronyms or transliterate (`जीएसटी`, `व्हाट्सएप`).
  - **Effort:** XS (5m).
- **[P2] `l10n_test.dart` one-way placeholder check, missing ARB check, and regex gap** — `test/l10n_test.dart:17-22,39-41,64,95-110`, `test/support/ui_strings.dart:5-14`
  - **What user sees / risk:** Only checks `placeholders(e).difference(placeholders(h))` (misses extra/typo Hindi placeholders); does not verify `lib/l10n/app_en.arb` vs `app_hi.arb` parity; `tr('...')` regex at `:64` misses `FixKaroLocalization.tr(...)` and `tr("...")`; no `customer_web` widget pumped in Hindi; `uiFolders` omits `lib/features/support`.
  - **Suggested fix:** Assert set equality for placeholders, add ARB key-parity check, unify regex, and include `lib/features/support` if present.
  - **Effort:** S (20m).

*(Other l10n tests checked by header/scope: `test/localization_test.dart:1-48`, `test/customer_language_test.dart:1-36`, `test/worker_hindi_completeness_test.dart:1-73`, `test/worker_i18n_completeness_test.dart:1-36`. Runtime execution: UNVERIFIED.)*

---

## 2. `truecaller_wiring.dart` Behaviour

**Verified (`lib/features/auth/truecaller/truecaller_wiring.dart:1-41`, `truecaller_login.dart:1-208`, `truecaller_login_section.dart:1-114`, `test/truecaller_login_test.dart:1-262`):**
- **Platform visibility (`truecaller_login_section.dart:31,86`):** Hidden (`SizedBox.shrink()`) on Web (`kIsWeb`), iOS (`defaultTargetPlatform != TargetPlatform.android`), or when `FeatureFlagService.instance.isEnabled(truecallerFlagKey, defaultValue: false)` is false.
- **Button states (`truecaller_login_section.dart:27-42,87-108`):** Pending `_status == null` → `SizedBox.shrink()`; `notUsable` → `truecaller.not_available`; `error` → `truecaller.sdk_failure`; `usable` → `OutlinedButton.icon` (`continue_with_truecaller_btn`), disabled (`onPressed: null`) with `CircularProgressIndicator` while `_busy` is `true`.
- **Error mapping (`truecaller_login.dart:55-61,165-206`, `truecaller_login_section.dart:49-71`):** Cancelled (`2,11,14` or 3-min timeout) → `truecaller.cancelled`; Unavailable (`5,16` / null challenge) → `truecaller.not_available`; Network (`NETWORK_ERROR`, `NETWORK_TIMEOUT`, `NO_INTERNET`) → `truecaller.no_network`; Role mismatch (`PHONE_REGISTERED_AS_CUSTOMER` / `PHONE_REGISTERED_AS_WORKER`) → role-specific copy; other backend rejections → `truecaller.rejected`.

### Findings — Truecaller
- **[P2] OTP and Truecaller buttons do not mutually disable each other while in flight** — `lib/features/profile/presentation/customer_login_screen.dart:249,260`, `lib/features/worker/presentation/worker_login_screen.dart:131,144`
  - **What user sees:** While Truecaller (`_busy`) is authenticating, the OTP button remains enabled (and vice versa), allowing concurrent login attempts.
  - **Suggested fix:** Share busy state between the OTP form and `TruecallerLoginSection` so either flow disables the other button while in flight.
  - **Effort:** S (15–20m).
- **[P2] No widget test for Truecaller in-flight `_busy` state** — `test/truecaller_login_test.dart`, `lib/features/auth/truecaller/truecaller_login_section.dart:38-40,103-106`
  - **What user sees / risk:** Button disable + spinner during `authorize()` has no regression test.
  - **Suggested fix:** Add a `Completer`-backed widget test asserting `onPressed == null` and `CircularProgressIndicator` while in flight.
  - **Effort:** XS (10m).

---

## 3. Customer Secondary Screens (24/24 Read in Full)

### P0 Findings (Customer Secondary)
1. **Serviceability check skipped on address tap & error state hidden** — `lib/features/booking/presentation/select_address_screen.dart:124-141,349-353,514-585`
   - **What user sees:** Tapping another saved address updates `_selectedAddress` without calling `_checkServiceability()`, leaving `_isServiceable` stale. When `checkServiceEligibility` fails (`_isServiceable == null`), `_serviceabilityMessage` is never rendered and there is no Retry button; `fetchAddressesFromBackend().catchError((_) {})` silently shows "No addresses saved" offline.
   - **Suggested fix:** Run `_checkServiceability()` on initial selection and every address tap; render `_serviceabilityMessage` + Retry when `_isServiceable == null`; show error + Retry when address fetch fails.
   - **Effort:** M (~1h).
2. **Reschedule modal hangs forever with spinner on weak network** — `lib/features/booking/presentation/reschedule_booking_modal.dart:54-81,102-118`
   - **What user sees:** `_fetchBackendAvailability()` has no `try/catch` (spinner stuck forever on error), and `checkBookingAvailability()` runs before `try/catch` at `:118` so a network throw leaves `_isSubmitting = true` permanently.
   - **Suggested fix:** Wrap both in `try/catch/finally` and show `userMessage(e)` + Retry.
   - **Effort:** S (~15m).
3. **"My Tickets" tab swallows all errors & falsely shows empty state** — `lib/features/profile/presentation/customer_support_screen.dart:374-400`
   - **What user sees:** `_fetchTicketsSafely()` catches all exceptions and returns `[]`, making `snapshot.hasError` (`:389`) unreachable; offline users see "No support tickets raised yet" with no Retry or `RefreshIndicator`.
   - **Suggested fix:** Propagate fetch error to render error + Retry UI and wrap list in `RefreshIndicator`.
   - **Effort:** M (~30m).
4. **Edit Profile bottom sheet overflows vertically when keyboard opens** — `lib/features/profile/presentation/profile_screen.dart:499-624`
   - **What user sees:** Non-scrollable `Column` overflows on 320–360dp phones when `viewInsets.bottom` grows.
   - **Suggested fix:** Wrap `Column` in `SingleChildScrollView` with `maxHeight: 0.9 * screenHeight`.
   - **Effort:** XS (~5m).

### P1 Findings (Customer Secondary)
- **Chat crashes on malformed `createdAt` & wipes draft on send failure** — `lib/features/booking/presentation/chat_screen.dart:142-143,305`. `_textController.clear()` runs before send succeeds; `.split('T').last.substring(0, 5)` throws `RangeError` on short strings. **Fix:** Clear only on `success == true`; parse `createdAt` safely. **Effort:** S (~15m).
- **Report Issue sheet opens "Create Dispute" if loading fails offline & ignores `null` create** — `lib/features/booking/presentation/report_issue_sheet.dart:84-106,146-158`. **Fix:** Set `_errorMessage` + Retry on load fail; show error if `res == null`. **Effort:** S (~20m).
- **Warranty Claim sheet shows "Ineligible" with no Retry on network error** — `lib/features/booking/presentation/warranty_claim_sheet.dart:75-96,236-267`. **Fix:** Track `_checkFailed` separately with Retry button. **Effort:** S (~15m).
- **Safety SOS sheet has no loading spinner & unguarded `tel:` launch** — `lib/features/booking/presentation/safety_sheet.dart:64,67-71,76`. **Fix:** Show spinner while `_isSending`; guard `launchUrl` with `canLaunchUrl` / fallback dialog. **Effort:** S (~15m).
- **Rewards Wallet masks offline failure as ₹0 balance** — `lib/features/profile/presentation/rewards_wallet_screen.dart:45-66`. **Fix:** Surface error banner + Retry when `fetchMyReferral`/`fetchPaymentHistory` fail. **Effort:** S (~15m).
- **Extra Work Quotes `_payBalance` leaves `_isBusy` stuck `true` if `payOnlineForBooking` throws** — `lib/features/booking/presentation/extra_work_quotes_card.dart:104-109`. **Fix:** `try/finally`. **Effort:** XS (~5m).
- **Address delete/default actions lack confirmation & error handling** — `lib/features/booking/presentation/select_address_screen.dart:422-437` (deletes without confirmation), `lib/features/profile/presentation/profile_screen.dart:986-989,1014-1016` (no `try/catch`). **Fix:** Add confirmation dialog + `try/catch` + `userMessage(e)`. **Effort:** S (~25m).
- **Map Location Picker has no Retry on reverse geocode timeout** — `lib/features/booking/presentation/map_location_picker_screen.dart:126-159`. **Fix:** Add Retry lookup button when `_geocodeFailed`. **Effort:** S (~15m).
- **Service Details Share button fakes copy without copying or sharing** — `lib/features/booking/presentation/service_details_screen.dart:233-241`. **Fix:** Call `SharePlus.instance.share` / `Clipboard.setData`. **Effort:** S (~15m).
- **Hardcoded English copy in Address, Schedule, and Service Details** — `address_form_sheet.dart:81,308,461` (`Home`/`Work`/`Other`), `select_address_screen.dart:42-50,158,275` (`Parent`/`Spouse`/etc.), `select_schedule_screen.dart:110-115,160-178,385` (`Jan`..`Dec`, `Mon`..`Sun`, `Custom Slot`, `Flexible`), `service_details_screen.dart:97,203` (`Starting ₹...`, `... saved!`). **Fix:** Wrap display labels in `tr()` / locale `DateFormat`. **Effort:** S.
- **320–360dp / font-scale horizontal & vertical overflows** — `profile_screen.dart:120-209,942-958,1609-1615`, `customer_support_screen.dart:231-280`, `select_schedule_screen.dart:238-255,269-356` (`height: 90` fixed), `service_details_screen.dart:688-704`, `booking_receipt_dialog.dart:168-183,210-235`, `address_form_sheet.dart:395-406`, `reschedule_booking_modal.dart:180-193`, `payment_receipt_screen.dart:121-143`. **Fix:** Add `Expanded`/`Flexible`/`SingleChildScrollView` and `minHeight` constraints. **Effort:** M.

### P2 Findings (Customer Secondary)
- `payment_history_screen.dart:256`: `Colors.grey[400]` at `11px` (~1.9:1 contrast); `map_location_picker_screen.dart:369,409`: `Colors.brown`/`Colors.grey` low contrast & `:421-425` Confirm tappable while `_isGeocoding`; `rewards_wallet_screen.dart:274,322-349`: `0xFF9E8E81` low contrast & unwrapped referral code.
- `booking_confirmation_screen.dart:144-155`, `booking_receipt_dialog.dart:229`, `warranty_claim_sheet.dart:98,295-305`: Missing double-tap / `_isSubmitting` guards (`DropdownButtonFormField` also lacks `isExpanded: true`).
- `address_form_sheet.dart:356-365,455-470`, `select_address_screen.dart:395-416`, `service_details_screen.dart:304-320,610-625`, `report_issue_sheet.dart:312-330`, `referral_screen.dart:74-80,207-220`: Tight rows (need `Wrap`/`Expanded`), missing login CTA when logged out, `userMessage(e)` usage.
- `payment_receipt_screen.dart:27,62-65` (`_canViewReceipt` omits `_paymentId.isNotEmpty`), `reschedule_booking_modal.dart:349-352` (`_getDayName` English), `notifications_screen.dart:23` (no `RefreshIndicator`), `profile_screen.dart:758-784,1505` (empty SnackBar if `message` null), `legal_pages.dart:15-43` (sheet lacks `maxHeight`).
*(No significant issues found in `late_fee_notice.dart` or `payment_method_selector_card.dart`.)*

---

## 4. Worker Secondary Screens (16/16 Read in Full)

### P0 Findings (Worker Secondary)
1. **Profile photo picker is a total dead end** — `lib/features/worker/presentation/worker_profile_view.dart:153-163,241-246,1044-1050`
   - **What user sees:** Tapping camera badge or "Upload photo" opens a sheet with "Take photo", "Choose from gallery", "Remove photo"; every option just calls `Navigator.pop` and does nothing.
   - **Suggested fix:** Wire `ImagePicker` + `WorkerPhotoService.compressForUpload` + `uploadAvatarBytes` + `updateProfile`, or hide until implemented.
   - **Effort:** M.
2. **Support ticket submission silently drops tickets offline** — `lib/features/worker/presentation/worker_support_screen.dart:300-327`
   - **What user sees:** Pops the sheet *before* `await _repository.createSupportTicket(...)` (`:316-317`); on network error (`null`), ticket is lost with zero error feedback. Empty fields (`:306`) silently ignore tap.
   - **Suggested fix:** Validate inline, `await` with spinner before popping, show error + Retry when `null`.
   - **Effort:** S.
3. **Certificate submission silently drops certificates offline** — `lib/features/worker/presentation/worker_certificates_screen.dart:88-98`
   - **What user sees:** Pops the sheet *before* `await _repository.createCertificate(...)` (`:91-92`); offline failures lose data with no feedback.
   - **Suggested fix:** Add `Form` validation, `await` with spinner before popping, show success/error SnackBar.
   - **Effort:** S.
4. **Schedule save shows false green success when offline** — `lib/features/worker/presentation/worker_schedule_calendar_screen.dart:61-75`
   - **What user sees:** Ignores `bool` returned by `updateWeeklySchedule(...)` and always shows green "Weekly working schedule updated" SnackBar even when offline.
   - **Suggested fix:** Check `final ok = await ...` and show error SnackBar + Retry when `!ok`.
   - **Effort:** XS.
5. **Voice Assist mic button does not record voice** — `lib/features/worker/presentation/worker_language_voice_screen.dart:100-111,224-252`
   - **What user sees:** Prominent mic `IconButton` only parses already-typed text in `_testCommandController`; confirming a command (`:100-111`) only shows a SnackBar without executing any action.
   - **Suggested fix:** Integrate real STT (`speech_to_text`) or label as a text simulator and remove the fake mic icon.
   - **Effort:** M.
6. **Performance scorecard fabricates 100% / 5.0★ metrics when offline** — `lib/features/worker/presentation/worker_performance_screen.dart:39-46,170`
   - **What user sees:** When `_metrics == null` (offline/error), UI shows 100.0% acceptance, 100.0% completion, 95.0% on-time arrival, 5.0★ rating, and a 100% 5-star bar.
   - **Suggested fix:** Show error + Retry state when `_metrics == null`.
   - **Effort:** S.

### P1 Findings (Worker Secondary)
- **Profile Edit lacks Form validation, loading guard, and error handling** — `worker_profile_view.dart:844-958` (`FixKaroInputField` validators never run; `updateProfile` unawaited, pops and claims success offline). **Fix:** Wrap in `Form`, validate, `await` with spinner. **Effort:** S.
- **Systemic silent offline failures across 9 worker screens** — `worker_support_screen.dart:30-36,526-549` (clears `_msgController` before send succeeds), `worker_activity_view.dart:57-73`, `worker_security_sessions_screen.dart:26-32,51-68,88-108` (offline shows "No other active devices"; no revoke double-tap guard), `worker_service_areas_screen.dart:26-32`, `worker_documents_screen.dart:36-43` (`fetchKycStatus` returns `null` so offline shows "Not Uploaded"; unguarded `setState`), `worker_certificates_screen.dart:27-33`, `worker_earnings_dashboard_screen.dart:118-138` (`_error` UI unreachable), `worker_incentives_screen.dart:35-42`, `worker_reviews_screen.dart:27-34`, `worker_schedule_calendar_screen.dart:39-59` (also ignores `startTime`/`endTime`, resetting to 09:00–18:00). **Fix:** Propagate errors, show error + Retry + `RefreshIndicator`, guard `mounted`. **Effort:** M.
- **Hardcoded English strings / missing `tr()`** — `worker_documents_screen.dart:19,28,39,65,71,82,88` (`Not Started`, `Aadhaar`, `PAN`, `Not Uploaded`, `Approved`, `Upload`/`Re-upload`), `worker_earnings_dashboard_screen.dart:23-31,230,232` (`Week`..`Custom Date Range`, `Transaction`), `worker_schedule_calendar_screen.dart:20-28,167` (`Monday`..`Sunday`), `worker_referrals_screen.dart:324` (`₹500 Reward Unlocked`, `jobs left`), `worker_reviews_screen.dart:102-106` (`5 Star`..`1 Star`), `worker_notifications_view.dart:163` (`Today`), `worker_activity_view.dart:336-342` (`m ago`/`h ago`/`d ago`). **Fix:** Replace with `tr()`. **Effort:** S.
- **Fake / hardcoded fallbacks** — `worker_reviews_screen.dart:136` (fabricates `'Excellent service quality and punctuality.'` even on 1-star reviews), `worker_referrals_screen.dart:46` (fabricates `'FIX${workerCodeDigits}'` offline), `worker_service_areas_screen.dart:35` (pre-fills `'Delhi'` for Tier-2/3 workers). **Fix:** Omit missing comments, show Retry on referral fetch failure, pre-fill `profile.currentCity`. **Effort:** S.
- **Disconnected language setting & low-contrast accessibility screen** — `worker_language_voice_screen.dart:144-163` (updates `WorkerLanguageVoiceService` without updating `FixKaroLocalization.instance`); `worker_accessibility_screen.dart:27,145,190` (`Colors.grey` low contrast in sunlight). **Fix:** Sync `FixKaroLocalization.instance.setLanguage(...)`; use `FixKaroTheme.mutedText`. **Effort:** S.
- **Small-screen header overflows** — `worker_notifications_view.dart:26-50` and `worker_security_sessions_screen.dart:165-178` (title `Text` without `Expanded` next to action button). **Fix:** Wrap title in `Expanded`. **Effort:** XS.

### P2 Findings (Worker Secondary)
- **Small-screen / font-scale row overflows & unscrollable sheet**: `worker_profile_view.dart:175-205`, `worker_support_screen.dart:569-574`, `worker_language_voice_screen.dart:56-61`, `worker_security_sessions_screen.dart:142-154`, `worker_documents_screen.dart:74-84`, `worker_certificates_screen.dart:46-54` (sheet `Column` not scrollable when keyboard opens), `worker_incentives_screen.dart:150-162`, `worker_performance_screen.dart:241-246`, `worker_referrals_screen.dart:132-163,320-326`, `worker_reviews_screen.dart:147-168`, `worker_schedule_calendar_screen.dart:131-149`.
- **Undersized tap targets**: `worker_profile_view.dart:150-164` (~26×26dp camera badge), `:425-429` (28dp height "Add" button).
- **Hardcoded English fallbacks & formatting**: `worker_support_screen.dart:363,486-487,559,572`, `worker_security_sessions_screen.dart:192-194`, `worker_service_areas_screen.dart:236-237`, `worker_certificates_screen.dart:152,156`, `worker_incentives_screen.dart:100-109,204,208-209`, `worker_referrals_screen.dart:272-273`, `worker_reviews_screen.dart:134-138`, `worker_earnings_dashboard_screen.dart:199-207,233` (raw `₹0.0` & ISO timestamps), `worker_activity_view.dart:268-270` (`-₹...` payouts colored green).
- **Minor UX / leak gaps**: `worker_notifications_view.dart:62-69` (no `RefreshIndicator`); `worker_profile_view.dart:834-842,962`, `worker_service_areas_screen.dart:35-37`, `worker_certificates_screen.dart:36-38` (undisposed modal `TextEditingController`s).

---

## UNVERIFIED Items
- Runtime execution of `flutter test test/l10n_test.dart` and `flutter test test/truecaller_login_test.dart`.
- Internals of `ApiClient`, `AuthRepository.signInWithServerSession`, `WorkerRepository.truecallerState`, and `WorkerRepository.signInWithTruecaller`.
