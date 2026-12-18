# Overnight login work: report

Plain summary of the four items. Every new login feature is behind a flag that is **OFF**. Nothing was pushed to or merged into `main` by the assistant.

## Branches and results

| Item | Branch and head | Merged into main | Branch CI | Main CI after merge | Verdict |
|---|---|---|---|---|---|
| 1. Role safety (no account changes role) | `role-safety-fix` `3a89194` | PR #15, `df51f9e` | #127 green | #131 green | merged |
| 2. Sessions, remembered device, step-up | `session-stepup` `97eeaa8` | PR #14 `4b913a8`, PR #16 `acc3195` (no content) | #132, #135 green | #134, #137 green | merged |
| 3. QR web login | `qr-web-login` `b6d7fd1` | PR #18, `70ab216` | #139 green | #141 green | merged |
| 4. These docs | `overnight-docs` | not yet | see the branch's latest run | - | ready to merge after its CI |

Test counts at the last full local run of each: item 1 backend 2009 and Flutter 797; item 2 backend 2035 and Flutter 809; item 3 backend 2054 (twice) and Flutter 825. Analyze: no errors or warnings.

## Merge order
Only `overnight-docs` is left; it changes documents only.

## Open decisions and blockers
- **Relayed QR:** a victim shown someone else's screen can type the number; the web session can create cash bookings. Planned: web bookings wait for confirmation in the app (audit-fixes).
- **Admin cannot list or end a customer's or worker's sessions** (audit-fixes).
- **A worker revoking one session is read as token theft** on that device's next refresh and signs out all their devices (audit-fixes).
- **`NODE_ENV` unset** skips the production guard and accepts development tokens: the server must set `NODE_ENV=production` (audit-fixes makes unset mean production).
- Deleting a worker payout destination needs no step-up; unknown flag keys default ON (audit-fixes).
- Worker and admin merged manifests could not be built locally (the local `google-services.json` has no worker app).
- Some clock-based test values remain: [TEST_HYGIENE_TODO.md](TEST_HYGIENE_TODO.md).

## Real-phone test checklist (nothing here has been tried on a device)
Two Android phones with SIMs, one with the Truecaller app and one without; a computer browser.

**Truecaller 1-tap** (details in [TRUECALLER_SETUP.md](TRUECALLER_SETUP.md))
- [ ] With Truecaller: button shows, sign in, same account again after log out; worker app too.
- [ ] Without Truecaller: the "install or use OTP" message, OTP works.
- [ ] Cancel on the consent screen; airplane mode; flag OFF shows nothing.
- [ ] Debug, release and **Play App Signing** SHA-1 registered; a Play internal-testing build signs in.

**Plugin side effects (`singleTask`, transparent background)**
- [ ] Press Home during a UPI / Razorpay payment, return by the launcher icon, payment completes.
- [ ] Press Home on the map screens and during live tracking; return; screens are intact.
- [ ] Notification taps and the back button behave.

**Step-up** (flag ON)
- [ ] Worker: add bank account, request payout, deactivate; each asks once. Truecaller and OTP both work. Cancel saves nothing.
- [ ] Customer: delete account asks first.
- [ ] A second phone or a reinstall asks for a fresh sign-in.

**QR web login** (flag ON)
- [ ] Website shows QR and number; app Profile > Log in on a computer scans it; camera permission asked once.
- [ ] Wrong number three times locks; expired code shows a new-code button.
- [ ] Browser can see and create bookings, and cannot change the profile or delete the account.
- [ ] "Signed in on the web" push arrives (needs FCM); ending the web session in the app signs the browser out.
- [ ] Behind the real proxy: location shows only if `TRUSTED_PROXY_GEO` is set.
