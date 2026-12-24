# Waiting on the founder

Date: 2026-12-24. No answer = I assume the default **in docs and prompts only**. It never authorises spending, deploying, migrations, settings changes or publishing.
Source note: the "39-item list" you mentioned is not in the repo, so this is built from `PILOT_POLICIES.md`, `FILL_INVENTORY.md`, `OPEN_QUESTIONS.md` and `FOUNDER_NEXT_72H.md`.

## Blocks the pilot
| Decision / action | Default if silent | Blocked without it |
|---|---|---|
| Domain, AWS account, spend for the server | None: nothing is created | Everything |
| Merge S0, then first admin (check unmerged `backend-journey-1`: server command with 2-step) | S0 stays an open task | Admin web |
| `DATA_ENCRYPTION_KEY` and keystore, 2 backups each | None | Server start, release APKs |
| SMS provider and DLT registration | MSG91 | Real-user OTP |
| Legal entity, address, developer name, GSTIN | Stay `[[FILL]]` | Legal pages, Razorpay, DLT, Play |
| Grievance officer, support/privacy email, helpline and hours | Founder is officer; mailboxes not assumed to exist | Legal pages, support |
| Lawyer/CA review; publish privacy, terms, deletion URLs | Not published | Inviting users, Play |
| Firebase (FCM) keys | Workers keep the app open | Job alerts |
| Truecaller | OFF | Nothing (OTP works) |
| Online payments / YouPI | Both OFF, cash only (online is ON in code: switch it off) | Nothing for a cash pilot |
| GST (P9) | 0% only if not registered; you must still change `gstPercent` | Correct customer prices |
| Prices and pincodes (`PILOT_CONFIRM_SHEET.md`) | As in the sheet | Data entry |

## Policies (defaults from `PILOT_POLICIES.md`)
| P | Default | Blocked / note |
|---|---|---|
| 1, 2 | Cancel free before travel; after, customer ₹0, worker ₹50 | Terms; ₹50 paid by hand |
| 3, 4 | After arrival via support, worker ₹100; customer no-show, worker ₹150 | Support script |
| 5 | Worker no-show: warning, then 7 days off; customer ₹50 coupon | Worker terms |
| 6, 7 | Refund by company UPI in 3 working days; cash dispute decided in 24 h | Needs company UPI ID |
| 8 | Extra work only if approved in the app | Terms |
| 10 | Round to nearest ₹1 (by hand) | Cash collection |
| 11 | Minimum ₹249; travel credit above ₹299 | Not in code; ₹199 services lose money |
| 12 | Offer open 30 min or 5 min; no-show report 30 min after start | Code does not do this yet |

## Needed before public launch
| Decision | Default if silent | Blocked |
|---|---|---|
| Play account type | Personal (needs the closed test) | Play schedule |
| Retention periods, encryption at rest, data regions | Stay `[[FILL]]` | Privacy policy, Data Safety |
| Police verification for workers | Optional, ID check in person | KYC policy |
| Worker targets, go/no-go numbers | No numbers assumed; decide at pilot review | Public go/no-go |
| Turn on `admin_totp_required` | OFF until every admin has enrolled | Nothing |
