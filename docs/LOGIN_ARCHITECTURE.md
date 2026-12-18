# Login architecture

How people sign in to FixKaro, which parts are switched on by flags, what we defend against, and what is **not verified until it is tried on real phones**. Every new method is behind a flag that is **OFF by default**; the phone-number OTP login always stays.

## Flows

| Flow | Who | Flag (Admin → App Control) | Entry points |
|---|---|---|---|
| Phone number + OTP | customer, professional | none (always on) | `/api/v1/auth/*`, `/api/v1/worker/auth/*` |
| Truecaller 1-tap | customer and professional Android apps | `login_truecaller_enabled` | `/api/v1/auth/truecaller/{state,verify}`, `/api/v1/worker/auth/truecaller/{state,verify}` |
| Sessions and remembered devices | customer, professional | none (part of sign-in) | `/api/v1/customer/sessions*`, `/api/v1/worker/account/sessions*` |
| Step-up (re-verify for sensitive actions) | customer, professional | `login_step_up_enabled` | `/api/v1/auth/step-up/*` |
| QR login on the website | customer web, customer Android app | `login_qr_web_enabled` | `/api/v1/auth/qr/*`, `/api/v1/customer/qr/*` |
| Admin console | staff | none | password + 2FA, separate endpoints. Admin and staff phone numbers can never sign in through any flow above. |

## Account rules (all flows)
- One phone number is one account with **one role**. The professional app never turns a customer into a professional and the customer app never accepts a professional's number (409 `PHONE_REGISTERED_AS_CUSTOMER` / `PHONE_REGISTERED_AS_WORKER`, no session, nothing changed).
- Truecaller and OTP both end in the same sign-in code, so the same rules and the same tokens apply.
- The phone number always comes from Truecaller's server-to-server answer or the OTP record. The apps never send one.

## Sessions
- A sign-in is a **session** (`sid`). Every token refresh keeps the same session. The access token carries `sid` and a client kind (`ck`: `app` or `web`) and ends the moment its session is ended.
- The app sends a device id (`x-device-id`) and a name (`x-device-label`). A refresh from a **different device**, or **90 days** after the last full verification, asks for a new sign-in (401 `REVERIFY_REQUIRED`; the session is removed).
- The person sees only their own sessions and can end any of them. A removed session cannot raise a theft alarm for the other sessions.
- Web sessions (below) end 7 days after they were approved, however often they refresh.

## Step-up (flag `login_step_up_enabled`)
Protects: saving or changing payout/bank details, requesting a payout, deleting or deactivating an account (including the professional's permanent deletion request).
- With the flag OFF nothing changes. With it ON the request needs a **fresh single-use proof** (5 minutes) tied to the user, the session and the purpose. A proof for one purpose, user or session is useless for another; a proof is consumed by a single atomic statement, so parallel requests cannot share it.
- The proof comes from Truecaller 1-tap again (the number Truecaller proves must be the account's own number) or an OTP to the account's own number, where an SMS provider is configured.
- If the flag cannot be read (database trouble, or a missing table outside the test environment) the guarded action stops with **503**; it is never treated as "off".
- Every issue, use and refusal is written to the audit log (no proof, code or full number in it).
- No phone-number-change endpoint exists, on purpose.

## QR login on the website (flag `login_qr_web_enabled`)
1. The website asks for a pairing and shows a QR and a 3-digit number. Only hashes of the id and secrets are stored; it expires after 2 minutes and works once.
2. The logged-in **customer Android app** scans the QR and shows the browser, a rough place, the time and a warning. The person types the 3-digit number shown on the computer. Three wrong numbers end the pairing.
3. Approval is bound to the approving customer. The website's next poll (its own poll secret, at most one per second) receives a **new web session once**, atomically; a second poll gets nothing.
4. The web session is labelled "Web: <browser>", has its own refresh token, lasts at most 7 days, and the person can end it from the app.
5. **Web sessions are default-deny** (`backend/src/services/web-session-policy.ts`): only the listed reads, booking create (5 per 10 minutes per person), booking quote/view, refresh and logout. Everything else is refused with 403 `WEB_SESSION_RESTRICTED` (session list/revoke, push token, saved payment methods, profile changes, photo upload, bank, payout, delete, step-up, QR approval).
6. The pickup location on the confirm screen is shown only when `TRUSTED_PROXY_GEO=true` (our own proxy sets and strips the geo headers).
The professional app has no QR login. The camera permission exists only in the customer app.

## Threat model (short)
| Threat | What stops it |
|---|---|
| Stolen phone number / SIM swap | Out of scope here; Truecaller and OTP both prove the number. Step-up asks again before money or deletion. |
| Stolen access token | 15 minutes, ends with its session, cannot pass step-up without a fresh proof. |
| Stolen refresh token | Rotation with reuse detection; a different device asks for a new sign-in. |
| Replayed or forged Truecaller state | Signed, single-use, 5-minute state; separate state for each step-up purpose. |
| Phished or relayed QR ("scan this") - **open risk**: the number match does not stop a relayed QR; the web session can create cash bookings (planned fix: web bookings wait for app confirmation) | The confirm screen names the browser and asks for the number on the computer; the web session it creates cannot touch money, bank details or the account itself, and the owner is told and can end it. Location is shown only when a trusted proxy supplies it. |
| Brute-forcing the match number | 3 tries per pairing (atomic), per-user approval limits, 2-minute expiry. |
| Flooding QR pairings | Per-address creation limit and pending cap (IPv6 counted by /64), a global pending cap, rows cleaned up. |
| Web session abusing the account | Default-deny allowlist (see above). |
| Staff/admin phone used on a normal login | Refused on every flow (403 `ADMIN_LOGIN_REQUIRED`). |
| Truecaller or our flags unreachable | Login falls back to OTP; step-up and QR stop with 503 rather than open up. |

## UNVERIFIED until real phones (nothing below has been seen on a device)
- Truecaller 1-tap end to end on a real phone with and without the Truecaller app; whether several SHA-1 fingerprints share one client ID; Play App Signing SHA-1.
- The `singleTask` launch mode and transparent background (needed by the Truecaller plugin) with Home-button interruptions, maps and UPI/Razorpay returns.
- The step-up dialog on a real phone (Truecaller consent and OTP SMS arrival).
- QR: camera scanning in real light, the worker and admin merged manifests (the local `google-services.json` has no worker app, so they could not be merged here), push alert delivery, behaviour behind the real proxy (location header), a real browser.
- SMS delivery and cost for step-up OTPs.

## Server settings these features need
| Setting | Why |
|---|---|
| `NODE_ENV=production` | The production guard runs only then. |
| `TRUST_PROXY` = hop count or CIDR list | Otherwise every user shares one address for rate limits (`true` is refused). |
| `TRUSTED_PROXY_GEO` | Leave unset unless the proxy sets and strips the geo headers. |
| `DATA_ENCRYPTION_KEY` | Bank numbers; production refuses to start without it. |
| `TRUECALLER_CLIENT_ID_CUSTOMER` / `_WORKER` | Public identifiers; without them Truecaller answers "not available". |
| `SMS_PROVIDER=production` + gateway | OTP login and OTP step-up. |

## Merged manifest check (camera)
After building, the customer app's merged manifest has `android.permission.CAMERA`; the worker and admin ones must not.
