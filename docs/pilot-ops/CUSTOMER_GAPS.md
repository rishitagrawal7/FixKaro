# Customer app and web: gap audit

2026-12-25, `main` ec4fa40. Read-only code audit for a cash-on-service pilot in Gwalior. Nothing was run on a phone, browser or server; live flag values and published settings are unknown. No backend test; CI not run. All rows are **open on main**.

**53 gaps: P0 13, P1 29, P2 11.** Same rows: `CUSTOMER_GAPS.csv`.

## Verdict

- **Android: not ready for strangers yet.** Fix G01-G06, G10-G12 first.
- **Web: do not open for the pilot** (recommendation). If you do, G07-G09 and G13-G20 are needed too.

## P0

| ID | Gap | Where | Sev | When | Owner | Fix |
|---|---|---|---|---|---|---|
| G01 | The accused worker can read a customer complaint and reply; the app labels that reply "FixKaro Support" | `backend/src/controllers/booking.controller.ts:2479-2495; backend/src/controllers/worker.controller.ts:4247,4287,4323; lib/features/booking/presentation/report_issue_sheet.dart:385,412` | P0 | Pilot must-have | Agent 2 + Agent 1 | Hide customer-opened tickets (first message CUSTOMER) from all worker ticket routes and drop assigned-worker access to customer disputes; keep the payout hold. Label replies by sender role. No migration. |
| G02 | The customer sees the worker's own tickets on the booking, including an SOS with GPS; a worker ticket also blocks the customer complaint | `backend/src/controllers/booking.controller.ts:2424-2434,2575-2579; backend/src/controllers/worker.controller.ts:6200-6212` | P0 | Pilot must-have | Agent 2 | Return and duplicate-check only customer-opened tickets. |
| G03 | The customer never sees the office's answer to a complaint, though the app says replies show there | `backend/src/controllers/admin.controller.ts:835-852; backend/src/controllers/booking.controller.ts:2742-2772` | P0 | Pilot must-have | Agent 2 then Agent 1 | Save the resolution note or reply as an ADMIN message and push the customer; add an admin reply box. |
| G04 | "We don't serve this address" whenever no matching worker is online right now, even for a later day | `backend/src/services/location-distance.service.ts:613-668; lib/features/booking/presentation/select_address_screen.dart:103-115` | P0 | Pilot must-have | Agent 2 | Decide serviceability from the service-area row only; worker count is information. A pincode with no row is not serviceable. |
| G05 | Cart "Custom time" is booked as 9:00 AM while the screen shows the chosen time | `lib/features/cart/presentation/checkout_screen.dart:921-924; lib/features/cart/presentation/review_order_screen.dart:132-148` | P0 | Pilot must-have | Agent 1 | Pass the chosen DateTime through; never fall back to 9:00; test 12 h and 24 h. Stopgap: hide Custom time. |
| G06 | Online pay options show although the pilot is cash only; with the flag off the booking is created and then payment fails with a wrong error | `lib/features/booking/presentation/payment_method_selector_card.dart:43; lib/features/booking/presentation/active_booking_tracking_screen.dart:898-918; lib/features/booking/presentation/extra_work_quotes_card.dart:187; lib/features/customer_web/presentation/views/customer_web_booking_view.dart:2424-2452; lib/core/services/feature_flag_service.dart:117` | P0 | Pilot must-have | Founder + Agent 1 + Agent 2 | Founder: online_payments_enabled OFF. App and web: hide every online button and chip unless the flag is on. API: refuse a non-cash booking when payments are off. |
| G07 | Web: "Pay online" stays active after "I paid in cash" (pay twice) | `lib/features/customer_web/presentation/views/customer_web_tracking_view.dart:899-921; backend/src/controllers/payment.controller.ts:129-133` | P0 | Pilot must-have | Agent 1 + Agent 2 | Hide both buttons while a cash claim exists; API refuses a new order while cash is pending. |
| G08 | Web: My Bookings, details and payment page offer to pay a booking already paid in cash | `lib/features/customer_web/presentation/views/customer_web_my_bookings_view.dart:807,847; lib/features/customer_web/presentation/views/customer_web_booking_details_modal.dart:1280; lib/features/customer_web/presentation/views/customer_web_payment_view.dart:55-65; lib/features/customer_web/presentation/customer_web_shell.dart:388` | P0 | Pilot must-have | Agent 1 | Use booking.isPaymentSettled everywhere and hide pay when a cash claim is recorded. |
| G09 | Web: "Confirm completion" calls a worker-only route, swallows the error and shows Completed while the job runs; the completion PIN disappears | `lib/features/booking/data/booking_repository.dart:377-388; lib/features/customer_web/presentation/views/customer_web_tracking_view.dart:859-895` | P0 | Pilot must-have | Agent 1 | Remove the button; completion comes from the worker's PIN only. |
| G10 | A customer with no booking is told to call a fake number 1800-123-FIXKARO; the Understood button uses a closed sheet's context | `lib/core/l10n/strings_customer.dart:859,1933; lib/features/profile/presentation/customer_support_screen.dart:253-313` | P0 | Pilot must-have | Agent 1 | Remove the number, fix the context and the literal \n, open ReportProblemSheet and the real contacts. |
| G11 | No support phone or WhatsApp unless someone publishes one in admin; go/no-go does not check it | `backend/src/controllers/app-control-plane.controller.ts:29,84; lib/core/config/support_config.dart:9-25` | P0 | Pilot must-have | Founder | Publish support.phone and support.whatsapp; verify the public config returns them. |
| G12 | No worker found: "Searching" for ever, with no time, support, reschedule or cancel | `backend/src/services/worker-dispatch.service.ts:248-266; lib/features/booking/presentation/active_booking_tracking_screen.dart:782-810,1161` | P0 | Pilot must-have | Agent 1 + Agent 2 + Founder | After N minutes show "taking longer, we will call you" with Call, Reschedule, Cancel; send one delay push and a founder alert. Founder sets N. |
| G13 | Web login needs real OTP SMS; with the staging stand-in no real customer can log in | `lib/features/customer_web/presentation/views/customer_web_auth_modal.dart:68-124; deploy/staging/bootstrap_server.sh:278-294` | P0 | Must-have if the feature is on | Founder | MSG91/DLT live (--mode pilot) or do not open web. |

## P1

| ID | Gap | Where | Sev | When | Owner | Fix |
|---|---|---|---|---|---|---|
| G14 | Web: "Confirm entry and start" fails but says the service started | `lib/features/customer_web/presentation/views/customer_web_tracking_view.dart:833-857; backend/src/controllers/booking.controller.ts:2209-2219` | P1 | Pilot must-have | Agent 1 | Remove it; show "give the start OTP to the professional". |
| G15 | Web: Chat tab without a booking shows messages as sent that are never sent | `lib/features/customer_web/presentation/customer_web_shell.dart:490-495; lib/features/customer_web/presentation/views/customer_web_chat_view.dart:109-156` | P1 | Pilot must-have | Agent 1 | Hide the tab; open chat only from a booking. |
| G16 | Web: the CSP blocks PIN lookup, so a valid PIN shows a connection error | `deploy/staging/Caddyfile:22; lib/features/home/data/pin_code_service.dart:103` | P1 | Pilot must-have | Agent 2 | Add api.postalpincode.in to connect-src, or use our service-area route. |
| G17 | Web: "Use my current location" never works | `lib/features/home/data/location_service_web.dart:26-34` | P1 | Pilot must-have | Agent 1 | Hide on web. |
| G18 | Web: tracking does not auto-update after a page refresh | `lib/features/customer_web/presentation/views/customer_web_tracking_view.dart:59-131` | P1 | Pilot must-have | Agent 1 | Start polling when the active booking first resolves. |
| G19 | Web: two tabs can sign the customer out everywhere (refresh token reuse) | `lib/core/services/storage_service.dart:182-183; lib/core/network/api_client.dart:235-242` | P1 | Pilot must-have | Agent 1 | Re-read the token from storage before refresh and lock across tabs. |
| G20 | Web build requires a Razorpay key even for cash only; support contacts in the web window are not tappable | `deploy/staging/build-web.ps1:10-20; lib/features/customer_web/presentation/views/customer_web_support_modal.dart` | P1 | Pilot must-have | Agent 2 + Agent 1 | Make the key optional; make phone and WhatsApp tappable. |
| G21 | Web QR session: repeat taps create several booking holds, and many buttons only return 403 | `lib/features/customer_web/presentation/views/customer_web_booking_view.dart:780-791; backend/src/services/web-session-policy.ts:22-107` | P1 | Must-have if the feature is on | Agent 1 + Agent 2 | Keep login_qr_web_enabled OFF for the pilot. |
| G22 | Home accepts any pincode; an outside user learns only at the address step | `lib/features/home/presentation/home_screen.dart:1337-1397` | P1 | Pilot must-have | Agent 1 | Call checkServiceArea and say which areas are served. |
| G23 | Unlisted pincode passes the area check, then pricing fails with "check your connection" | `backend/src/services/location-distance.service.ts:597-611; lib/core/network/user_message.dart:8-65` | P1 | Pilot must-have | Agent 2 + Agent 1 | With G04; map AREA_NOT_SERVICEABLE. |
| G24 | Guest cart checkout: the whole address form, then "sign in again" with no sign-in button | `lib/features/cart/presentation/cart_screen.dart:431-437` | P1 | Pilot must-have | Agent 1 | Ask for login before checkout. |
| G25 | Rs 199 on home and details becomes Rs 234.82 at summary (18% tax, not disclosed earlier) | `lib/features/home/presentation/home_screen.dart:2003-2011; lib/features/booking/presentation/service_details_screen.dart:748-758` | P1 | Pilot must-have | Founder + Agent 1 | Founder/CA set gstPercent; show tax-inclusive price or "+ tax". |
| G26 | No cancel rule shown before confirm; Terms say a fee applies, pilot policy is Rs 0 | `lib/features/booking/presentation/late_fee_notice.dart:37; lib/core/l10n/strings_common.dart:209` | P1 | Pilot must-have | Agent 1 + Founder | Fixed line "free to cancel; after arrival call support"; align Terms (EN, HI). |
| G27 | Cart review hides a failed price quote and still offers Confirm | `lib/features/cart/presentation/review_order_screen.dart:116-161,321-432` | P1 | Pilot must-have | Agent 1 | Show error with Retry; block confirm without a quote. |
| G28 | Map picker opens on Delhi and can overwrite typed Gwalior values | `lib/features/booking/presentation/map_location_picker_screen.dart:73-74,144-220` | P1 | Pilot must-have | Agent 1 | Default to Gwalior; disable Confirm until GPS or a map move. |
| G29 | "Use current GPS" says it failed when it worked | `lib/features/booking/presentation/address_form_sheet.dart:277-292` | P1 | Pilot must-have | Agent 1 | Reverse-geocode, or say "location saved, enter PIN". |
| G30 | "Booking Confirmed!" with no worker yet and no next steps or support | `lib/features/booking/presentation/booking_confirmation_screen.dart:53-137` | P1 | Pilot must-have | Agent 1 + Founder | "Booking received", three next steps with cash amount, Support button. |
| G31 | No support entry on login, address, summary or confirmation | `lib/features/profile/presentation/customer_login_screen.dart; lib/features/booking/presentation/booking_summary_screen.dart:1079-1108` | P1 | Pilot must-have | Agent 1 + Founder | Add "Need help? Call / WhatsApp" using SupportConfig. |
| G32 | Tracking screen has only Safety: no support, report, reschedule or cancel | `lib/features/booking/presentation/active_booking_tracking_screen.dart:285-338` | P1 | Pilot must-have | Agent 1 | Add a help card with the same rules as My Bookings. |
| G33 | "Professional did not come" is hidden behind the map's Full View; raw ID shown as reference | `lib/features/booking/presentation/booking_tracking_sheet.dart:842-848; lib/features/booking/presentation/active_booking_tracking_screen.dart:1491-1502` | P1 | Pilot must-have | Agent 1 | Show it on the main screen after slot start; use displayReference. |
| G34 | Chat messages send no push; worker photos in chat are not shown | `backend/src/controllers/worker.controller.ts:5806-5816,8229-8256; lib/features/booking/presentation/chat_screen.dart:313` | P1 | Pilot must-have | Agent 2 + Agent 1 | Push each message; render the image. |
| G35 | No arrival push; pushes are silent while the app is open | `backend/src/services/booking-state.service.ts:124-132; lib/features/profile/services/customer_fcm_service.dart:117-120` | P1 | Pilot must-have | Agent 2 + Agent 1 | Send arrival push; show an in-app banner. |
| G36 | Payment card appears during work and says the service is completed | `lib/features/booking/presentation/active_booking_tracking_screen.dart:836-837; lib/core/l10n/strings_customer.dart:331` | P1 | Pilot must-have | Agent 1 | Show only after completion; before that "pay after the job". |
| G37 | "Waiting for the professional to confirm cash" never updates; no cash push | `lib/features/booking/presentation/active_booking_tracking_screen.dart:142-145; backend/src/controllers/cash-collection.controller.ts:720` | P1 | Pilot must-have | Agent 1 + Agent 2 | Keep polling until paid; push "cash received". |
| G38 | Completed but unpaid bookings have no payment status or way back | `lib/features/booking/presentation/bookings_list_view.dart:837` | P1 | Pilot must-have | Agent 1 | Show "due / paid" and View details on completed cards. |
| G39 | Worker photo is never shown; empty name can crash the card | `lib/features/booking/presentation/active_booking_tracking_screen.dart:695-706` | P1 | Pilot must-have | Agent 1 + Founder | Show avatar with fallback; require a photo at onboarding. |
| G40 | Completion PIN is shown from the start beside the start OTP | `backend/src/services/service-otp.service.ts:218-223` | P1 | Pilot must-have | Agent 2 | Return each code only in its own stage. |
| G41 | "Official payment receipt" offered for unpaid or cancelled bookings; PDF lacks "not a tax invoice" | `lib/features/booking/presentation/booking_receipt_dialog.dart:55-63,196-198; lib/core/services/pdf_receipt_service.dart:95` | P1 | Pilot must-have | Agent 1 + Founder | "Booking summary" until paid; add the line to the PDF. |
| G42 | "My Tickets" omits complaints and warranty claims it says it lists | `lib/features/profile/presentation/customer_support_screen.dart:376-407` | P1 | Pilot must-have | Agent 2 + Agent 1 | One list of tickets, disputes and claims with latest reply. |

## P2

| ID | Gap | Where | Sev | When | Owner | Fix |
|---|---|---|---|---|---|---|
| G43 | Express banner over-promises and opens the first service | `lib/features/home/presentation/home_screen.dart:733-811` | P2 | Pilot must-have | Agent 1 | Hide for the pilot. |
| G44 | Share button says "link copied" and copies nothing | `lib/features/booking/presentation/service_details_screen.dart:233-241` | P2 | Pilot must-have | Agent 1 | Remove or copy a real link. |
| G45 | Web: PIN "110070" shown when none chosen; login terms line has no links | `lib/features/customer_web/presentation/views/customer_web_location_modal.dart:262; lib/features/customer_web/presentation/views/customer_web_auth_modal.dart:415-424` | P2 | Pilot must-have | Agent 1 | "Select location"; link Terms and Privacy. |
| G46 | Terms and Privacy show a red DRAFT line | `lib/core/l10n/strings_common.dart:211` | P2 | Pilot must-have | Founder | Final legal text. |
| G47 | Service details can show the base price instead of the area price | `lib/features/booking/presentation/service_details_screen.dart:68-97` | P2 | Later | Agent 2 + Agent 1 | Pass pincode to /services/:id. Must-have if area prices are used. |
| G48 | Cash total has paise | `lib/features/booking/presentation/booking_summary_screen.dart:1055` | P2 | Later | Founder + Agent 2 | Round on the server if the founder confirms; manual rule until then. |
| G49 | English text left in the Hindi flow | `lib/features/cart/presentation/checkout_screen.dart:844-948; lib/features/booking/presentation/booking_confirmation_screen.dart:117` | P2 | Later | Agent 1 | Use tr() and label helpers. |
| G50 | Notification and language settings are not saved; pushes are English only | `backend/src/controllers/customer-profile.controller.ts:79-82,205-208` | P2 | Later | Agent 2 + Agent 1 | Hide toggles; bilingual push text. Storing preferences needs a migration (approval). |
| G51 | Cancel dialog would say free even if cash late fees were switched on | `lib/features/booking/domain/booking_model.dart:626-629` | P2 | Later | Founder + Agent 1 | Keep late_fee_cash_enabled OFF; fix text before enabling. |
| G52 | Weak reschedule sheet hides suggested slots; rate push opens a screen without Rate | `lib/features/booking/presentation/bookings_list_view.dart:386` | P2 | Later | Agent 1 | Use RescheduleBookingModal; add Rate on tracking. |
| G53 | Browser OTP sessions have full app rights in local storage | `backend/src/services/session.service.ts:38-51` | P2 | Later | Founder + Agent 2 | Decide a shorter lifetime for browser sessions. |

## Web: hide or disable in the pilot

| What | How |
|---|---|
| Online payment (all buttons, UPI/Card chips) | Flag `online_payments_enabled` OFF, plus code (G06) |
| YouPI, QR login | `payment_youpi_enabled`, `login_qr_web_enabled` stay OFF (default) |
| "Confirm entry", "Confirm completion" | Code (G09, G14) |
| Chat tab without a booking, "Use my current location" | Code (G15, G17) |
| Chat flags | `chat_enabled` and `emergency_disable_chat` had no enforcing code found: do not rely on them |

## Already working on main

- Repeat taps and timeouts do not create duplicate bookings (same key kept).
- Release builds never show a fake "Booking Confirmed".
- Cash is server-confirmed: the customer's tap is only a claim; extra work is charged only after approval.
- Safety sheet: 112, support, share location; it never claims an alert was sent.
- Verified badge shows only for VERIFIED workers. Book Again, cancel, reschedule, review and delete account routes exist.
- Lists and tracking show errors with Retry, not a false empty state. Web CORS and route refresh had no blocker.
- Push plumbing exists; delivery needs Firebase server keys and `google-services.json` for the customer app (**not verified**).

## Fix prompt: Agent 2 (paste as is)

```
Customer pilot gaps, backend. In this order:
1. G01, G02, G03, G42: complaint privacy (a worker must never read or answer a customer complaint; a customer must never see worker tickets or SOS; office replies reach the customer). Keep the payout hold.
2. G04, G23: serviceability from the ServiceArea row only, never from who is online.
3. G06, G07: refuse non-cash booking when payments are off; refuse a new online order while a cash claim is pending.
4. G12, G34, G35, G37: delay push and alert, chat push, arrival push, cash-received push.
5. G40: each OTP/PIN only in its own stage.
6. G16, G20: CSP and web build script.
Rules: branch from latest origin/main; read docs/pilot-ops/CUSTOMER_GAPS.md for file:line; no schema change or migration without founder approval; add a test that fails without each fix; run the relevant tests; no merge, no deploy; report changed files, checks run, risks.
```

## Fix prompt: Agent 1 (paste as is)

```
Customer pilot gaps, Flutter. In this order:
1. G05 (custom time booked as 9:00), G06 (hide online pay when off).
2. G10, G31, G11 display: no fake number, support reachable from login, address, summary, confirmation.
3. G01 labels, G12, G30, G32, G33: after-booking states and help.
4. G36, G37, G38, G41: payment status and receipt wording.
5. G22, G24, G26, G27, G28, G29, G25 (after founder's tax answer), G39.
6. Only if web opens: G07, G08, G09, G14, G15, G17, G18, G19, G45.
7. G43, G44.
Rules: branch from latest origin/main; read docs/pilot-ops/CUSTOMER_GAPS.md for file:line; no schema change or migration without founder approval; add a test that fails without each fix; run the relevant tests; no merge, no deploy; report changed files, checks run, risks.
```

## Founder decisions

1. Web in the pilot: yes or no (recommendation: no).
2. `online_payments_enabled` OFF (G06).
3. Support phone and WhatsApp (G11).
4. GST registered or not (G25); cancel wording (G26); minutes before "taking longer" (G12); worker photo required (G39); final legal text (G46).
