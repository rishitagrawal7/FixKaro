# Truecaller 1-tap login: setup and test plan

"Continue with Truecaller" is an extra choice on the customer and worker **Android** login screens. The phone-number OTP login is unchanged and always stays. The button is off until you finish this page.

## How it works
1. The app asks our server for a single-use **state** (valid 5 minutes).
2. The Truecaller app shows its consent screen; the app gets an authorization code back.
3. The app sends the code, the state and its PKCE verifier to our server. The server exchanges the code at Truecaller and reads the verified phone number. **The number never comes from the app.**
4. The server then signs in (or creates) the user exactly as the OTP login does, and returns the same tokens.

Not used, on purpose: Truecaller's missed-call/OTP fallback ("deprecating soon" in their docs), call-log and phone-state permissions, iOS and web.

## What you must register (6 credentials)
Console: Truecaller developer console for **Android apps** (sdk-console-noneu.truecaller.com). Sign up with a team email, create a project, then **add credential → Android** for each row. Give only the package name and the SHA-1.

| # | App | Package name | SHA-1 of |
|---|---|---|---|
| 1 | Customer | `in.fixkaro.customer` | debug key |
| 2 | Customer | `in.fixkaro.customer` | release / upload key |
| 3 | Customer | `in.fixkaro.customer` | Play App Signing key |
| 4 | Worker | `in.fixkaro.worker` | debug key |
| 5 | Worker | `in.fixkaro.worker` | release / upload key |
| 6 | Worker | `in.fixkaro.worker` | Play App Signing key |

It is not stated whether several SHA-1s can share one client ID. If the console gives one client ID per credential, use the **release** one for the build you ship; keep the others for testing.

The admin app (`in.fixkaro.admin`) is not registered and has no Truecaller button.

## Getting the SHA-1s (none of these is a secret)
- **Debug:** in `android/` run `./gradlew signingReport` and read the `SHA1` of the `debug` variant of `customerDebug` / `workerDebug`.
- **Release / upload:** the same report shows the release variant once `android/key.properties` exists. Or run `keytool -list -v -keystore <your upload keystore>` and copy only the `SHA1:` line. Never paste the keystore password anywhere.
- **Play App Signing:** Play Console → your app → Test and release → **App integrity** → App signing → copy **SHA-1 certificate fingerprint** of the *App signing key certificate* (not the upload key). Builds installed from Play use this one.

## Where the client IDs go (public values, not secrets)
- **Apps:** `android/local.properties` (not committed): `TRUECALLER_CLIENT_ID_CUSTOMER=...` and `TRUECALLER_CLIENT_ID_WORKER=...` (or pass `-PTRUECALLER_CLIENT_ID_CUSTOMER=...` to the build). Empty means the SDK cannot start and the app says so.
- **Server:** environment variables `TRUECALLER_CLIENT_ID_CUSTOMER` and `TRUECALLER_CLIENT_ID_WORKER` (the same IDs). Without them the endpoints answer "not available".

## Also used to confirm sensitive actions (step-up)
With `login_step_up_enabled` ON, saving payout details, requesting a payout and deleting an account ask for Truecaller 1-tap again (or an OTP to the account's own number). The number Truecaller returns must be the account's own. No extra credential is needed. See [LOGIN_ARCHITECTURE.md](LOGIN_ARCHITECTURE.md).

## Turning it on
1. Ship builds with the client IDs set; set the server variables.
2. Admin → App Control → **Login with Truecaller** (`login_truecaller_enabled`): ON. It is OFF by default; turning it OFF hides the button within a minute and makes the endpoints return "not available". Existing OTP logins are never affected.

## What people see
Android, flag ON: the button when Truecaller is usable. If Truecaller is not installed or the SDK cannot be used, a message ("Truecaller app install karein ya OTP se login karein") and the normal OTP login. Separate messages for: cancelled, no internet, SDK failure, and Truecaller/our server refusing the number. Hidden on web, iOS and while the flag is OFF.

## Test plan: two real Android phones with SIMs (nothing here can be tested without them)
Phone A: Truecaller installed and signed in. Phone B: Truecaller **not** installed. Use a debug build with credential 1/4 registered (and a release build for 2/5, then a Play internal-testing build for 3/6).
1. A, flag ON: button shows → tap → consent → signed in as the Truecaller number, new customer created. Log out, repeat: same account.
2. A, worker app: same; a new number lands on registration, an existing worker on the home screen.
3. B, flag ON: no button; the install message shows and OTP login still works.
4. A, tap then press back on the consent screen: "cancelled" message, OTP still works. Repeat with the popup dismissed.
5. A, airplane mode before tapping: "no internet" message; turn it on mid-way: same.
6. Flag OFF: no Truecaller text at all on either screen.
7. Sign in as a number that belongs to an admin/staff account: refused, no session.
8. Dual-SIM phone: note which number Truecaller returns.
9. After each login check Admin → audit log for `TRUECALLER_LOGIN_SUCCEEDED` / `_FAILED` (no code or token in it).
10. Wrong fingerprint check: install a build signed with an unregistered key and see which error Truecaller gives (expect "invalid partner").
11. Android back-button and notification taps still behave (the activity now uses `singleTask` and a transparent background mode, as the plugin requires). `singleTask` applies to the whole app: **pay with Razorpay, press Home mid-payment, come back by tapping the launcher icon, and check the payment still completes**; also smoke-test the map screens (transparent background).
12. Step-up ON: in the worker app add a bank account and request a payout; each asks to confirm once. Cancel: nothing is saved. A wrong or second use of a confirmation is refused.
13. Delete account (customer) with step-up ON: asks to confirm first.
14. Merged manifest check: after `flutter build apk --debug --flavor customer`, open `build/app/intermediates/merged_manifests/customerDebug/` and confirm no `READ_PHONE_STATE`, `READ_CALL_LOG` or `ANSWER_PHONE_CALLS` came in with the SDK.

## Known open points (unverified until step 1-11 above)
Whether several SHA-1s share a client ID; the exact consent-screen behaviour with the transparent activity; Truecaller's quotas, cost and review time (their docs state none); plugin 1.2.0 was released 13 months ago.
