# Truecaller fallback for Customer and Worker login

**Status** · The shared Flutter UI is behind `login_truecaller_fallback_enabled`, default OFF. Production always reports this option unavailable and keeps the existing Normal OTP path. There is no native manual-verification call, manifest change, server request, or session creation from this feature.

## What the installed plugin supports

`truecaller_sdk 1.2.0` depends on native Android OAuth SDK **3.2.1**. The older OAuth 3.0 documentation describes the manual flow requested here. The shipped Flutter 1-tap path initializes `OPTION_VERIFY_ONLY_TC_USERS`; it needs none of the phone permissions below and remains unchanged.

The cached plugin README documents `OPTION_VERIFY_ALL_USERS` for manual verification. It requires `READ_PHONE_STATE` and `READ_CALL_LOG`, plus `ANSWER_PHONE_CALLS` on Android 8+ or `CALL_PHONE` on older Android. These are for detecting the missed call. The Kotlin bridge's `requestVerification` accepts the phone and country only. It has no SMS-only selector, and `verifyOtp` completes a challenge that has already been issued. The legacy SDK 2.8 material describes SMS fallback when permissions are denied for eligible partners. That does not establish a supported no-manifest SMS-only entry point for the installed bridge. [[DECIDE]] Keep normal OTP and obtain written confirmation from Truecaller of a permission-free initiation path before wiring native fallback.

| SDK event | Client behavior once integration is approved |
|---|---|
| Existing one-tap unavailable, declined or `verification` | Offer manual verification and Normal OTP. Do not reuse the OAuth authorization code for a manual grant. |
| `missedCallInitiated`, `otpInitiated`, `imOtpInitiated` | Start countdown from the callback TTL string in seconds. Bind the request nonce to the server-issued state. Block resend until TTL expires and honor provider and server throttling. |
| `missedCallReceived` | In a separately approved missed-call flow, invoke `verifyMissedCall` with the name. |
| `otpReceived`, `imOtpReceived` | The code can be entered manually. Retriever autofill is optional and requires provider dashboard configuration. Call `verifyOtp` with name and code for the active attempt. |
| `verificationComplete`, `verifiedBefore` | Take the manual token and matching nonce from the callback. The second event carries them in the returned profile. Ask FixKaro to confirm the grant before using a session. |
| SDK `exception`, failure, no callback, wrong/expired code, limit | Cancel stale listeners, ignore late callbacks from another attempt, show a localized retry or Normal OTP. Treat missing or invalid TTL as unavailable. Do not expose provider payloads. |

The asynchronous native bridge reports normal manual results through the stream. Its Android handlers do not call MethodChannel `result.success` after successful invocation, so a future adapter must use events and bounded failure handling and must not wait indefinitely for the method future.

## Proposed endpoints for Agent 2

For Customer, use `POST /api/v1/auth/truecaller/fallback/state` and `POST /api/v1/auth/truecaller/fallback/verify`. For Worker, use the corresponding paths under `/api/v1/worker/auth/truecaller/fallback/`. Both endpoints enforce the new OFF-by-default flag server-side and use the existing device headers. They are proposals and are not called by Flutter in this PR.

- **State** accepts JSON `{phoneE164}` and, on success, returns the standard `{success:true,data:{state,expiresAt}}` envelope. Create opaque, short-lived, one-use state bound to the role route, normalized phone and device. Pass that state to the manual SDK as its request nonce. Throttle initiation across role, phone, device and IP with the existing login-abuse budgets. Do not accept a client-selected TTL.
- **Verify** accepts `{state,requestNonce,accessToken}` in JSON. Require exact nonce/state equality, the same device and role, unexpired unused state, and replay protection for the provider grant. Verify the token server-to-server with Truecaller's manual-token validation endpoint and server-configured `clientId`. Compare the canonical phone and country with the state-bound number. The linked 3.0 page documents validation for drop-call grants. Confirm that Truecaller applies the same endpoint and audience checks to the permitted SMS grant for this partner and SDK version before enabling. Do not accept any raw OTP or client-reported verified phone.
- On success consume state atomically and return the same role-specific login/session envelope as normal OTP (`data.user`, `data.tokens.accessToken`, `data.tokens.refreshToken`, and the existing onboarding indicators). Enforce the same account, role, session and onboarding checks as normal OTP. Only the response from FixKaro can install a session.
- **Errors** use the standard `{success:false,error:{code,message,requestId}}` shape. Use 401 `TRUECALLER_PROOF_INVALID` for grant or nonce rejection, 410 `TRUECALLER_CHALLENGE_EXPIRED` for stale state, 409 `TRUECALLER_PROOF_REPLAYED` for consumed grants, 429 `TRUECALLER_RATE_LIMITED` with `Retry-After` for configured limits, and 503 `TRUECALLER_FALLBACK_UNAVAILABLE` if disabled or if provider validation is unavailable. Preserve role conflict errors from current OTP. A wrong OTP is rejected by the SDK before this endpoint is called.
- Never log phone names, OTPs, grants, state/nonce or session tokens. Mask phone in operational logs. Protect the provider request URL from access logging and tracing because its path contains a token. Use the configured per-flavor provider identity. Store only the state and hashed replay material needed for verification and expiry.

## References

[Truecaller manual flow](https://docs.truecaller.com/truecaller-sdk/android/oauth-sdk-3.0.0/getting-release-ready/testing-your-verification-flow/non-truecaller-user-verification-flow), [provider token validation](https://docs.truecaller.com/truecaller-sdk/android/oauth-sdk-3.0.0/integration-steps/non-truecaller-user-verification/server-side-validation), [legacy SMS fallback](https://docs.truecaller.com/truecaller-sdk/android/sdk-v2.8.0-deprecating-soon/getting-release-ready/testing-your-verification-flow/non-truecaller-user-verification-flow), and locally installed package `README.md`, `lib/src/truecaller.dart`, `truecaller_callback.dart` and `android/src/main/kotlin/com/truecallersdk/TruecallerSdkPlugin.kt`.
