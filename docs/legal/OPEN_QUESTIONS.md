> **DRAFT, needs CA/lawyer review (DPDP Act).**

# Open questions

Facts that code alone could not settle, and gaps the code shows.

## Fix or decide before launch (seen in code)

1. ~~Worker deletion leaves data behind.~~ Fixed on branch `erasure-aadhaar-fixes`: date of birth, gender, city, PIN code, last location and profile text are cleared. Still kept: work areas, schedule and selected services. Decide whether those need clearing.
2. ~~ID numbers are stored as typed.~~ Aadhaar is now stored as the last 4 digits only (new rows and a data migration for old ones). PAN, licence, passport and voter ID numbers are still stored as entered, and the document **images** still show the full Aadhaar number to reviewers. Lawyer to advise on whether to collect Aadhaar images at all.
3. **No automatic retention.** No job purges old OTP rows, audit logs, chats or SOS records.
4. **Names can survive deletion** in copies such as invoice `customerName` and other denormalised name fields. Only phone and email are swept from all text columns.
5. **Old public text is wrong.** `web/privacy-policy.html` says deletion within 30 days (code: immediate) and mentions only Razorpay. `PLAY_STORE_DATA_SAFETY.md` lists background location (not in the manifest). `backend/config/play_store_checklist.md` omits photos, IDs and worker location. Replace these with the new drafts.
6. **In-app legal text is shorter** than these drafts and does not mention Truecaller, Firebase, ID documents or worker tracking.
7. **Consent record.** Is consent for workers (ID documents, location) captured and stored? Only customer terms consent was seen.
8. **Age check.** The 18+ check was seen in the worker app; server enforcement and a customer age gate were not verified.

9. **QR login records.** Account deletion does not explicitly remove `web_login_pairings` rows; they are only cleared periodically after expiry. City lookup works only if `TRUSTED_PROXY_GEO` is set in production.

## Business facts to supply (`[[FILL]]`)

- Legal entity, address, GSTIN, developer name on Play.
- Grievance Officer; privacy and support emails and phones. (Code defaults to `support@fixkaro.in`; old docs mention `privacy@fixkaro.in`. Confirm the mailboxes exist.)
- Public URLs for the privacy policy and deletion page.
- Retention periods: accounting records, logs, backups. The backup runbook states 30 daily and 12 monthly; confirm it actually runs.
- Cancellation fee, refund timeline, commission, payout cycle, warranty exclusions, jurisdiction.

## Production setup not visible in code

- Which SMS provider (`msg91` or generic gateway), hosting provider, database region, Firebase Storage region.
- Is the database and its backup encrypted at rest?
- Are Truecaller login, YouPI and online payments switched on at launch?
- Data processing terms signed with each provider?
- Server and proxy log retention, and what those logs contain.
- Is search query text logged with anything identifying?

## Third parties

- Nominatim public server: its usage policy and whether sending coordinates is acceptable for launch.
- api.postalpincode.in: who runs it and what it logs.
- Truecaller and YouPI: do their terms make them processors (not "shared") for Data safety?
- Google Maps, Razorpay, Firebase and Truecaller SDKs: check each vendor's published Data safety guidance for data they collect on their own.

## Build

- No current worker release manifest was available; re-check permissions on the signed bundles.
- Which SDK adds `NFC` and `READ_BASIC_PHONE_STATE`?
- The customer build declares the location foreground service it may not need.
