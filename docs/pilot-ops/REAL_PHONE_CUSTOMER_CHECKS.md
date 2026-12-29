# Customer app: 15 checks on a real cheap phone

Use a test account and a test booking you can cancel. Do each step in Hindi (पहली बार भाषा हिंदी रखें). Note Pass/Fail and take a screenshot of any Fail.

1. **Install the APK** from the pilot bundle (check `SHA256SUMS.txt` first; see APK_DISTRIBUTION.md).
   Expected: installs, icon says FixKaro, opens without crashing.
2. **First start.**
   Expected: 3 intro screens (बारी-बारी से "आगे", या "छोड़ें"). After closing and reopening, they do not show again.
3. **Login with your mobile number and OTP.**
   Expected: OTP arrives, you reach Home. A wrong OTP shows a clear Hindi message, not a code or English error.
4. **Choose a service and "अभी बुक करें".**
   Expected: price, "what is included" and the cancel rule are visible before you confirm.
5. **Add an address** with a map pin and a landmark (कॉलोनी / पास की पहचान), pick a time and confirm with pay-after-work.
   Expected: "बुकिंग मिल गई", the booking appears in "मेरी बुकिंग" with the same price.
6. **Track the booking** and tap "Share booking / बुकिंग शेयर करें".
   Expected: status in plain words; the shared text has no PIN or OTP.
7. **Pay cash after the work** (ask the test worker to finish the job).
   Expected: the app asks you to pay the professional in cash and shows the same amount; after you confirm, it waits for the professional to confirm.
8. **Rate the job** (stars, then submit).
   Expected: saved once; the booking then shows your rating and does not ask again, even after a restart.
9. **Cancel a second test booking** before the professional sets out.
   Expected: a confirmation question first; then status "रद्द". Any fee shown must match what you saw before booking.
10. **Help.** Open "मदद चाहिए?" and the FAQ; try "समस्या बताएं" from a booking.
    Expected: call/WhatsApp buttons work, or are not shown at all if support numbers are not set (not a dead button).
11. **Offline.** Turn mobile data and Wi-Fi off, open the app, try to book.
    Expected: "इंटरनेट नहीं है" message; no success message; after data is back it works without reinstalling.
12. **Large text.** Phone Settings > Display > Font size: largest. Open Home, checkout, tracking.
    Expected: all buttons visible and tappable, no yellow-black overflow stripes.
13. **Rotate** the phone on Home, address form and tracking.
    Expected: nothing disappears and typed text stays.
14. **Kill the app mid-booking.** Add a service to the cart, go to checkout, swipe the app away, reopen.
    Expected: still logged in, cart still there; no booking was created unless you confirmed.
15. **Kill just after confirming.** Confirm a booking and swipe the app away at once, then reopen "मेरी बुकिंग".
    Expected: at most **one** booking (never two). If it is there, do not book again.

Result: ____ / 15 pass. Phone model: ________ Android: ____ Date: ______
