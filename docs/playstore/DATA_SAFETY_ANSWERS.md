> **DRAFT, needs CA/lawyer review (DPDP Act). Confirm against the exact release build before submitting.**

# Play Console: Data safety answers

Apps: `in.fixkaro.customer`, `in.fixkaro.worker`. Source: app and backend code on `main`.

## Overview questions

| Question | Answer |
|---|---|
| Collects or shares required user data? | Yes |
| All data encrypted in transit? | Yes. Release config blocks cleartext except localhost and development addresses. The production API must be HTTPS |
| Account creation methods | Phone OTP, Truecaller (QR code signs an existing customer in on the website) |
| Users can delete account in app? | Yes |
| Deletion URL | [[FILL: public URL hosting DATA_DELETION.md]] |
| Privacy policy URL | [[FILL: public URL hosting PRIVACY_POLICY.md]] |

**"Shared" rule used below:** Google does not count transfers to service providers acting for us (SMS, Firebase, hosting, payment processing), or transfers the user expects from an action they start (assigned professional or customer), as sharing. So "Shared = No". Confirm this for Truecaller, YouPI, Nominatim and the PIN code API (see OPEN_QUESTIONS.md).

"Deletable" means removed or blanked by account deletion. "Partly" is explained in the note.

## Customer app

| Data type | Collected | Shared | Required | Purpose | Deletable |
|---|---|---|---|---|---|
| Name | Yes | No | Yes | Account, app functionality | Partly: kept on invoices |
| Email address | Yes | No | Optional | Account | Yes |
| Phone number | Yes | No | Yes | Account, app functionality, security | Yes |
| Address | Yes | No | Yes for bookings | App functionality | Partly: city, state, PIN stay |
| User IDs | Yes | No | Yes | Account, app functionality | Partly: anonymised ID stays |
| Approximate location | Yes | No | Optional | App functionality | Yes (address coordinates) |
| Precise location | Yes | No | Optional | App functionality | Yes (address coordinates) |
| Purchase history | Yes | No | Yes | App functionality, legal records | No: kept as anonymous records |
| User payment info | Yes, via Razorpay SDK; FixKaro stores no card number | No | Optional | Payments | Saved methods: yes |
| Photos | Yes (review photos) | No | Optional | App functionality | Yes |
| Other in-app messages | Yes (chat) | No | Optional | App functionality | Yes |
| Other user-generated content | Yes (reviews, tickets, claims) | No | Optional | App functionality | Partly: star rating stays |
| Crash logs | Yes (Crashlytics, release) | No | Yes | Analytics | No in-app control |
| Diagnostics | Yes | No | Yes | Analytics | No in-app control |
| Device or other IDs (FCM token, app device ID, Firebase installation ID) | Yes | No | Yes | App functionality, security | Push token and sessions: yes |

## Worker app

All customer rows that apply (name, email, phone, address, user IDs, location, photos, messages, content, crash logs, diagnostics, device IDs), plus:

| Data type | Collected | Shared | Required | Purpose | Deletable |
|---|---|---|---|---|---|
| Other personal info: date of birth, gender, languages, experience | Yes | No | [[FILL: confirm which are mandatory]] | Account, app functionality | Yes (cleared on account deletion) |
| Other personal info: government ID type and number (Aadhaar: last 4 digits only) | Yes | No | Yes | Fraud prevention, compliance | Yes |
| Photos: ID documents, profile photo, job proof, support | Yes | No | ID and proof: yes | App functionality, compliance | Yes |
| Files and docs: KYC or certificate PDF | Yes | No | Optional | Compliance | Yes |
| Precise location, also while app is in background during an active job | Yes | No | Yes while on a job | App functionality (tracking, dispatch) | Yes (last recorded point cleared on account deletion) |
| Other financial info: bank account, IFSC, UPI ID, earnings | Yes | No | Yes for payouts | App functionality | Bank/UPI: yes. Earnings records: no |

The professional's name, profile and live location are shown to their customer. This is part of the service the professional starts by accepting a job.

QR web login (customer): the camera only reads the code on the phone, so no photo is collected. The server keeps browser type, approximate city when available, and a hash of the browser's IP.

## Declare "not collected"

Contacts, SMS or emails, call logs, microphone/audio, videos, calendar, health, web history, installed apps, race, religion, sexual orientation, political views, advertising ID.

`app activity`: the backend has an app-events endpoint, but the apps do not call it today.
