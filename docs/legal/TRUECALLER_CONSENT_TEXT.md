> **DRAFT, needs CA/lawyer review (DPDP Act). Check against Truecaller's current SDK branding and consent rules before use.**

# Truecaller consent text

## What the code does

- The button shows only when the server flag `login_truecaller_enabled` is on, the app has a Truecaller client ID, and Truecaller is usable on the phone.
- Scopes requested: `openid`, `phone`. The server reads only the verified mobile number (India only). It does not store a Truecaller name, email or photo.
- The server audit log keeps the result, the last 4 digits and the IP address. For customers it also records terms consent.
- OTP login stays available.

## Text already in the app

- EN: "By continuing with Truecaller you agree to our Terms of Service and Privacy Policy."
- HI: "Truecaller से जारी रखकर आप हमारी सेवा की शर्तों और गोपनीयता नीति से सहमत होते हैं।"

## Proposed text (not yet in the app)

Show next to the button, with both document names as links.

**English**

> Continue with Truecaller to sign in. Truecaller will share your verified mobile number with [[FILL: entity name]] (FixKaro) to create or open your account. We also record your IP address and the time for security. By continuing you agree to our Terms of Service and Privacy Policy. You can log in with OTP instead.

**हिंदी**

> साइन इन के लिए Truecaller से जारी रखें। Truecaller आपका सत्यापित मोबाइल नंबर [[FILL: कंपनी का नाम]] (FixKaro) को देगा, ताकि आपका खाता बने या खुले। सुरक्षा के लिए हम आपका IP पता और समय भी दर्ज करते हैं। जारी रखकर आप हमारी सेवा की शर्तों और गोपनीयता नीति से सहमत होते हैं। चाहें तो OTP से भी लॉगिन कर सकते हैं।
