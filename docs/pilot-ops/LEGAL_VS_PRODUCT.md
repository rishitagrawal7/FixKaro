# Legal text vs what the product does

Checked by reading code at main @ `aafcf7c`; nothing was run. Not legal advice. **TRUE** = code does it. **FALSE** = code does otherwise. **UNPROVEN** = not decidable from code. **PARTLY** = true only in some cases.

Short paths: `TERMS`, `PRIVACY`, `DELETION` = `docs/legal/*.md`. `common` / `customer` / `web` = `lib/core/l10n/strings_*.dart`.

All legal documents are drafts with `[[FILL]]` (entity, grievance officer, refund time, GSTIN, retention, courts). **That alone blocks public launch.**

## Fix first (FALSE)

| Claim | Where | Verdict | What happens | Fix |
|---|---|---|---|---|
| "All technicians undergo ... police background verification" and skills assessment | customer:72 | **FALSE** | No police or skills field in the schema; the old endpoint that answered this was switched off (`customer-profile.controller.ts:585`) | Say "ID documents checked" |
| "Background-checked, trained", "uniformed ... genuine parts" | web:130, 283, 477; customer:331 | UNPROVEN | Same: only `verificationStatus = VERIFIED` is enforced for offers (`worker-dispatch.service.ts:129`) | Remove until there is a process and a record |
| "After that a cancellation fee applies. It is shown before you confirm." | TERMS:30; common:196 | **PARTLY** | Online-paid: yes (`booking_model.dart:620-631`). Cash: dialog says free and no fee is taken while `late_fee_cash_enabled` is off (PILOT_POLICIES P2) | Say the fee applies to online-paid bookings, or change policy to "no fee" (P2 default is ₹0) |
| "Once the professional has arrived, contact support instead." | TERMS:31; common:196 | **FALSE** | Arrival only writes an audit record; status stays en route (`worker.controller.ts:6072-6100`), so the customer can still cancel (PJ-02) | A2: set arrived status or check the arrival record on cancel |
| "Once the technician has arrived, cancellations are non-refundable" | customer:1019 | **FALSE** | Same as above; also contradicts TERMS:31 | Align with TERMS after PJ-02 |
| "₹99 dispatch fee ... to compensate the worker for travel and fuel" | customer:1014, 1016 | **FALSE** | Fee is configurable (`booking.controller.ts:550`), online only; P2 default charges ₹0 and pays the partner ₹50 by hand | Show the server's fee; do not say it goes to the partner |
| Refund "5 - 7 business days", "next statement", "automated refund processing" | customer:48-53, 1010 | **FALSE / UNPROVEN** | Some refunds are manual (cash, YouPI, founder approval); P6 default is 3 working days | One wording, founder's number |
| "Taxes & Regulatory Fees (5% GST)" | common:305 | **FALSE** | `gstPercent` default is 18; registration not confirmed (P9) | No rate until the CA answers; print the configured rate |
| Receipt shared as "Tax Invoice" | `pdf_receipt_service.dart:155` vs common:240 | **FALSE** | App says "not a tax invoice" | Rename to "receipt" |
| "Professionals' bank account numbers are encrypted" | PRIVACY:91 | TRUE, incomplete | Only `isBank` is encrypted; UPI IDs are stored plain (`worker.controller.ts:2859`) | Say so, or encrypt UPI IDs |
| "Your phone number is never shared with them" | common:194; PRIVACY:69 | **PARTLY** | Ratings list sends the partner the last 4 digits (`worker.controller.ts:4141-4155`) | Show first name only, or disclose |
| Privacy text in the app (name, phone, address, location only) | common:194 | **FALSE** (incomplete) | Omits ID documents, photos, bank/UPI, payments, chat, device data; partners are told "as the privacy policy explains" (`worker_consent.dart:94`) | Show the full policy in both apps |
| "For safety (SOS) alerts" collected and handled | PRIVACY:26, 58 | **FALSE** (outdated) | Apps no longer send SOS alerts | Remove; keep TERMS:56 |

## Checked and mostly right

| Claim | Where | Verdict | Note / fix |
|---|---|---|---|
| Partners' identity documents are checked | TERMS:11; common:196 | UNPROVEN | Only verified partners get offers; admin can set VERIFIED (`admin.controller.ts:1046`) and no code check found that documents exist. Make it a written rule or a code check |
| 18 or above | TERMS:15; PRIVACY:112 | PARTLY | Customer sign-up has a declaration (`legal_consent.dart:79`); no date-of-birth check found for partners. Add one |
| One number cannot be both roles | TERMS:17 | TRUE | `PHONE_REGISTERED_AS_WORKER` / `_AS_CUSTOMER` |
| Full price with taxes before booking | TERMS:22; common:196 | TRUE | Quote screen; total keeps paise (PJ-28) |
| Extra work only after you approve | TERMS:23; common:196 | TRUE | Quote approval. Founder price changes are a separate admin path: confirm they also need the customer's yes |
| Cash or UPI after service, or online | TERMS:24 | UNPROVEN | Depends on server flags and keys |
| Cancel free until partner is on the way | TERMS:29 | TRUE | `booking.controller.ts:1862` |
| Same problem within 30 days redone, no labour charge | TERMS:36; common:196; customer:1023 | TRUE, loosely | Claim accepted for 30 days (`warranty.controller.ts:16-56`), counted from the booking's last update, not completion. The redo itself is manual |
| "30-Day Guarantee" | customer:1019, 1021 | UNPROVEN | Use "warranty", one word everywhere |
| Partners share location on an active job | TERMS:42; PRIVACY:39; `strings_worker.dart:894` | TRUE | Tracking starts per job. "Not tracked at other times" not proven on a device (run T16) |
| Partners hand over cash they owe | TERMS:43 | PARTLY | Cash in hand is tracked; collection is manual |
| SOS alerts nobody; 112, support, share location | TERMS:56 | TRUE | Set a real support number (`SUPPORT_PHONE`) |
| No contacts, SMS, call log, microphone permission | PRIVACY:49 | TRUE in our manifests | Verify on the built APK's permission list |
| No advertising SDK, data not sold | PRIVACY:65 | TRUE (SDK) | None in `pubspec.yaml`; "not sold" is a policy promise |
| HTTPS in release apps | PRIVACY:90 | TRUE | `scripts/release/build_apks.ps1:51` |
| Signed links, secure token storage | PRIVACY:92-93 | TRUE | Token storage falls back to plain preferences if secure storage fails (`storage_service.dart:42`) |
| QR request expires in 2 minutes, old ones cleared | PRIVACY:28 | TRUE | Cleared when a new request comes (`qr-login.service.ts:125`) |
| Data kept until account deleted | PRIVACY:99 | TRUE | No scheduled purge of logs, OTP or audit rows found; lawyer may require periods |
| Records kept after deletion without contact details | PRIVACY:100; DELETION:45 | TRUE | Period is `[[FILL]]`; nothing deletes them later |
| In-app and website deletion, immediate | DELETION:9-21 | PARTLY | Exists. Second OTP-account deletion can fail after files are removed (PV-02 open on main; `backend-journey-1` has a fix, not merged). Run T07 |
| Refused while something is open | DELETION:23-27 | TRUE | `account-erasure.service.ts:44-112` |
| OTP asked again before deletion | DELETION:15 | PARTLY | Only when `login_step_up_enabled` is on (default off). "May be asked" is acceptable |
| Listed data removed or blanked | DELETION:33-39 | TRUE on reading | `account-erasure.service.ts:179-264`; support-ticket photos may stay in storage (PV-07) |
| Truecaller: phone only; audit keeps last 4 digits and IP | TRUECALLER_CONSENT_TEXT:8-9 | UNPROVEN | Not re-traced here beyond the consent record (`truecaller-auth.controller.ts:138`) |
| Proposed Truecaller text with entity name | TRUECALLER_CONSENT_TEXT (proposed) | n/a | App shows the short line (common:66); partner login shows no Truecaller note (PV-03) |
| "By continuing, you agree to FixKaro Partner Terms" | `strings_worker.dart:289` | **FALSE** | TERMS:38-44 has `[[FILL]]`; no partner terms screen (the links show the general terms) |

## PILOT_POLICIES defaults the legal text does not mention

None of these are approved, and several are manual: partner no-show ₹150 (in code), ₹50 trip credit, ₹100 visit credit, ₹50 coupon, cash refund in 3 working days, 24 h dispute decision, ₹249 minimum order (not enforced). Do not print any of them until the founder ticks the box.

## Questions for the lawyer (15)

1. Is FixKaro a marketplace/intermediary or the service provider, and who is liable for damage, theft or injury at a home?
2. What may we say about partner checks, and is police verification required for home visits in Gwalior?
3. Are partners contractors? What commission, penalty and incentive terms must be written?
4. Can we charge a late-cancellation fee, and how must it be disclosed for cash and online?
5. What refund timeline and method must we promise (online, cash, UPI)?
6. What exclusions and parts charges may the 30-day warranty have?
7. Is our liability limit and indemnity wording enforceable against consumers?
8. Who must be Grievance Officer, with what response times (E-Commerce Rules, IT Rules, DPDP)?
9. May we collect Aadhaar images, or must we mask them or use another ID? How long may we keep them?
10. What consent wording and withdrawal route do ID, location and Truecaller need under DPDP, in Hindi and English?
11. What retention periods apply to bookings, payments, tax records, logs, photos and backups?
12. Is an 18+ tick enough, or must we check partners' age by document?
13. Is the SOS screen wording (no alert sent) enough to avoid a safety-service duty?
14. GST registration, invoice format and TDS on partner payouts (with the CA): what may the app print today?
15. Which language version governs, and is in-app acceptance by "By continuing" enough?
