# Google / Firebase key restrictions (project `fixkaro-ff614`)

Filled 2026-12-10 from `gradlew signingReport` and `lib/firebase_options.dart`. No key values are written here.
Keys are identified by the first 8 characters of their SHA-256 fingerprint (`key#...`), so match them in
Google Cloud by the platform they belong to.

Google Cloud Console → APIs & Services → **Credentials** → open the key → set the two sections below → Save.
Changes take up to 5 minutes.

## 1. Android key (`key#843aead2`): customer, worker and admin apps

**Application restrictions → Android apps.** Add each row:

| Package name | SHA-1 certificate fingerprint | Certificate |
|---|---|---|
| `in.fixkaro.customer` | `9D:83:F4:53:E8:56:67:2C:0E:FF:9B:E0:E9:50:2B:24:AA:D3:6F:55` | debug (this machine) |
| `in.fixkaro.worker` | `9D:83:F4:53:E8:56:67:2C:0E:FF:9B:E0:E9:50:2B:24:AA:D3:6F:55` | debug (this machine) |
| `in.fixkaro.admin` | `9D:83:F4:53:E8:56:67:2C:0E:FF:9B:E0:E9:50:2B:24:AA:D3:6F:55` | debug (this machine) |
| `in.fixkaro.customer` | _release SHA-1: add when the release keystore exists_ | release |
| `in.fixkaro.worker` | _release SHA-1: add when the release keystore exists_ | release |
| `in.fixkaro.admin` | _release SHA-1: add when the release keystore exists_ | release |
| all three | _Play Console → App integrity → App signing key SHA-1_ | Play App Signing |

**API restrictions → Restrict key:**
- Firebase Installations API (`firebaseinstallations.googleapis.com`)
- FCM Registration API (`fcmregistrations.googleapis.com`)
- Firebase Cloud Messaging API (`fcm.googleapis.com`)
- Firebase Crashlytics API (`firebasecrashlytics.googleapis.com`)

> **Release signing is not set up.** There is no `android/key.properties`, so the release builds of all three
> apps are signed with the debug key (`signingReport`: `customerRelease / workerRelease / adminRelease →
> Config: debug`). Create the upload keystore and `key.properties` (both git-ignored) before a Play Store
> build, then run `cd android; .\gradlew signingReport` and add the release SHA-1 rows above.

## 2. Web / Windows key (`key#e5eb95dc`)

Not used by the customer web build, which does not start Firebase.

**Application restrictions → Websites (HTTP referrers):**
```
https://fixkaro.in/*
https://app.fixkaro.in/*
https://admin.fixkaro.in/*
https://staging.fixkaro.in/*
https://staging-admin.fixkaro.in/*
http://localhost/*
http://127.0.0.1/*
```
**API restrictions:** Firebase Installations API, FCM Registration API.

There's no Windows release, so deleting this key is also fine. The Windows build uses it, and referrer limits would block it there.

## 3. iOS / macOS key (`key#a2d8d74e`)

**Application restrictions → iOS apps:** `com.example.fixkaroApp`. This is still the Flutter placeholder bundle ID; change it
in Xcode and in the Firebase console before any iOS build, then restrict the key to the real bundle ID.
**API restrictions:** same four Firebase APIs as the Android key.

## 4. Maps SDK key (not in the repository)

Gradle reads it from `-PGOOGLE_MAPS_API_KEY`, `android/local.properties` (`MAPS_API_KEY` or `GOOGLE_MAPS_API_KEY`), or the
`GOOGLE_MAPS_API_KEY` environment variable.

**Application restrictions → Android apps:** the same package-name / SHA-1 rows as section 1.
**API restrictions:** Maps SDK for Android (`maps-android-backend.googleapis.com`) only.

## 5. After restricting

1. Billing → Budgets & alerts: add a monthly budget alert for the project.
2. Firebase console: confirm the deployed Storage rules match `storage.rules`, and that Firestore and Realtime Database are
   unused or locked.
3. On a phone: log in to the customer and worker apps, receive one push notification, and see one test crash in Crashlytics.
4. Rotate a key only if usage looks abnormal. Rotating needs new `google-services.json` files and `firebase_options.dart`
   (`flutterfire configure`), plus a rebuild and reinstall of the apps, before the old key is deleted.

The keys above were committed before 2026-12-10 and remain in Git history. History is not being rewritten, so the
restrictions are what protect them.
