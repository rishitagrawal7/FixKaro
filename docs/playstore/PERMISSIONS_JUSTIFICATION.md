> **DRAFT. Re-check against the merged manifest of the signed release bundle.**

# Permissions justification

Source: local Gradle merged manifests (`customerRelease` built 2026-12-16; `workerDebug` built 2026-12-08, older than current `main`) and `android/app/src/main/AndroidManifest.xml`. No worker release manifest was available. These builds predate QR web login; the CAMERA row comes from the source manifests on `main`.

| Permission | App | Added by | Justification |
|---|---|---|---|
| CAMERA | Customer only (removed from Worker and Admin) | App, mobile_scanner | Scan the QR code that signs the customer in on a computer. Images are not saved or uploaded |
| INTERNET | Both | App | Talk to the FixKaro server |
| ACCESS_NETWORK_STATE | Both | App, plugins | Detect offline state and retry |
| ACCESS_FINE_LOCATION / ACCESS_COARSE_LOCATION | Both | App | Customer: fill the service address. Worker: dispatch and live arrival tracking |
| FOREGROUND_SERVICE, FOREGROUND_SERVICE_LOCATION | Both declare; only Worker uses | App, geolocator | Keeps location updates running during an active job, with a visible notification |
| WAKE_LOCK | Both | App, Firebase | Keep tracking and message delivery working with the screen off |
| POST_NOTIFICATIONS | Both | App, Firebase | Booking, job and account alerts |
| com.google.android.c2dm.permission.RECEIVE | Both | Firebase Messaging | Receive push messages |
| READ_BASIC_PHONE_STATE | Both | An SDK | [[FILL: confirm which SDK adds it]] |
| NFC | Both | An SDK | [[FILL: confirm which SDK adds it]] |
| com.truecaller.permission.sdk.internal.read_account_state | Customer (expected in Worker too) | Truecaller SDK | Check whether Truecaller sign-in is usable |
| `<applicationId>.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` | Both | AndroidX | Internal, protects app receivers |

## Not declared

- **CAMERA in the Worker app:** removed; its photos use the system camera app (`image_picker`).
- **READ/WRITE storage, READ_MEDIA_\*:** not requested.
- **ACCESS_BACKGROUND_LOCATION:** not requested. The older `PLAY_STORE_DATA_SAFETY.md` says the worker app declares it; do not repeat that in Play Console.
- Contacts, SMS, call log, microphone: not requested.

## Foreground service declaration (Play Console → App content)

- Type: **location**.
- App: Worker (the Customer build declares the same service; consider removing it).
- Text: "When a professional accepts a job and travels to the customer, the app shares their location so the customer can see arrival progress. A persistent notification is shown. Tracking stops when the professional is no longer on the way."
- Video to record: accept job → start travel → notification visible → customer sees location → arrive, notification gone.
- [[FILL: video URL]]

## Location disclosure

Show an in-app explanation before the system location prompt in the worker app. [[FILL: confirm it exists on the release build]]
