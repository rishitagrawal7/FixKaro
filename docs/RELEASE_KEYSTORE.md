# Android release keystore

One **upload keystore** signs the customer (`in.fixkaro.customer`) and worker (`in.fixkaro.worker`) apps.
With Play App Signing, Google holds the app-signing key and this is the *upload* key. If you lose it,
Play support can reset it, which takes days. If someone else gets it, they can push updates as FixKaro.

## 1. Create it (once)

```powershell
powershell -ExecutionPolicy Bypass -File scripts\release\make_keystore.ps1 -WriteKeyProperties
```

- It asks for the passwords (hidden, typed twice, minimum 12 characters) and never prints them.
- It writes `%USERPROFILE%\fixkaro-keys\fixkaro-upload.jks` (PKCS12, RSA 2048, alias `fixkaro-upload`,
  valid ~27 years). It refuses any folder inside a git checkout and never overwrites an existing keystore.
- `-WriteKeyProperties` writes `android/key.properties`, after checking that git ignores it.
- It prints the **SHA-1/SHA-256 fingerprints**, which are public. Add them to the Maps key restriction
  (`docs/KEY_RESTRICTION_CHECKLIST.md`) and to Firebase.

Options: `-OutDir D:\keys`, `-Alias name`, or leave out `-WriteKeyProperties` to write that file yourself.

## 2. Back it up to two places today

The keystore file **and** both passwords, kept apart:

| # | What | Where (pick two places you control) | Done |
|---|------|-------------------------------------|------|
| 1 | `fixkaro-upload.jks` | Encrypted USB drive / external disk, stored at home | ☐ |
| 2 | `fixkaro-upload.jks` | Second copy: encrypted cloud vault (e.g. a password manager's file attachment), **not** a public drive link | ☐ |
| 3 | Store + key password, alias | Password manager entry "FixKaro upload key" | ☐ |
| 4 | Same passwords | Sealed paper copy kept with the USB drive, or a second person you trust | ☐ |

Check the backup by running `keytool -list -keystore <backup copy>` once. It should ask for the password
and show `fixkaro-upload`.

**Never:** email it, put it in WhatsApp, commit it, or keep it only on this laptop.

## 3. `android/key.properties` template

`android/key.properties.example` is the committed template. The real file is gitignored
(`android/.gitignore`: `key.properties`, `**/*.jks`, `**/*.keystore`; root `.gitignore` too).

```properties
storePassword=<keystore password>
keyPassword=<key password>
keyAlias=fixkaro-upload
storeFile=C:/Users/<you>/fixkaro-keys/fixkaro-upload.jks
```

`storeFile` is resolved from `android/app/`, so use an absolute path for a keystore that sits outside the repo.
Check it before every release with `git check-ignore -v android/key.properties`: it must print a rule.

## 4. How the build uses it (`android/app/build.gradle.kts`)

- If `android/key.properties` exists, the `release` build type signs with it.
- **Customer/worker release builds without it fail on purpose** (`[SIGNING ERROR] android/key.properties not found`).
  A release build without a valid `GOOGLE_MAPS_API_KEY` fails too.
- Debug builds are unaffected.
- **Admin** release builds are exempt from that check. Without `key.properties` they are debug-signed. They are
  internal only, so never upload an admin APK to Play.

## 5. Build

See `docs/LAUNCH_CHECKLIST.md` section 3 for the `flutter build appbundle --release --flavor customer|worker` commands.
