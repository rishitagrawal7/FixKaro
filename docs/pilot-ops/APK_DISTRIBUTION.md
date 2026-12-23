# APK distribution kit (pilot, before Play Store)

How pilot customers and workers get the apps while they are not on Play. One rule above all: **people install only
files that come from the FixKaro pilot group, and only ones that pass the checksum check.**

## Never use the old APKs
`C:\FixKaro\customer-release.apk` and `worker-release.apk` (and anything named `com.example.*`) are old test builds:
package `com.example.fixkaro.*`, signed with a different key (`9D:83:...:6F:55`). They cannot be updated to the real app,
they point at the wrong server, and Truecaller/Maps will not work in them. Delete them. `make_release_bundle.ps1`
refuses them.

## Make a bundle (laptop, after every release build)
```powershell
powershell -ExecutionPolicy Bypass -File scripts\release\build_all.ps1 -ApiBaseUrl https://staging-api.<domain> -RazorpayKeyId rzp_test_<yours> -ServerEnvChecked -ServerSshKey $HOME\fixkaro-keys\fixkaro-lightsail-fixkaro-staging -ExpectMode staging
powershell -ExecutionPolicy Bypass -File scripts\release\make_release_bundle.ps1 -ApiBaseUrl https://staging-api.<domain>
```
Result: `build\release-bundle\fixkaro-pilot-<version>-<date>\` plus a `.zip` of it:

| File | For |
|---|---|
| `FixKaro-Customer-<v>.apk` | customers (`in.fixkaro.customer`) |
| `FixKaro-Partner-<v>.apk` | workers (`in.fixkaro.worker`) |
| `SHA256SUMS.txt` | the checksums (`sha256sum -c` format) |
| `verify_checksums.ps1` / `.sh` | check the files on Windows / Linux / Mac / Termux |
| `INSTALL_HINGLISH.md` | install, Play Protect, Truecaller, update: send this with the APK |
| `VERSION.txt` | version, commit, packages, signing SHA-1, API address |
| `CHANGELOG.txt` | what changed since the last tag |

The script stops unless both APKs have the right package names and the upload-key SHA-1
`AA:D9:3E:2D:FF:83:CD:B5:A4:3B:E9:A4:A8:AA:55:63:47:78:11:AF`. Before a new release, raise `version:` in `pubspec.yaml`
(the `+N` build number must go up, or Android refuses the update) and tag the commit (`git tag pilot-rc-N`) so the
next changelog starts there.

## Share it
- Post the zip (or the right APK + `INSTALL_HINGLISH.md`) in the pilot WhatsApp group, pinned, with the SHA-256 line
  from `SHA256SUMS.txt` in the message text. Customers get only the customer APK; workers only the partner APK.
- Do not put the APKs on a public link. Remove old versions from the group so nobody installs them.
- At worker onboarding, install it for them (WORKER_ONBOARDING_CHECKLIST.md) and check Settings > Apps > FixKaro
  Partner shows the version from `VERSION.txt`.

## What users will see (all covered in INSTALL_HINGLISH.md)
1. Chrome "file might be harmful": Download anyway.
2. "Install unknown apps": allow for Chrome / WhatsApp / Files, then switch it off again afterwards.
3. Play Protect "Unsafe app blocked" or "Scan app": More details > Install anyway (or scan, then install).
4. Truecaller 1-tap appears only if the Truecaller app is installed and signed in; otherwise OTP login.
5. Update: install the new APK over the old one, **do not uninstall first** (login and offline data would go).
   "App not installed / package conflicts" means a different signing key: the file did not come from us.

## Verify (team)
```powershell
cd build\release-bundle\fixkaro-pilot-<v>-<date>
powershell -ExecutionPolicy Bypass -File verify_checksums.ps1
```
Expected: `OK` for both files and `All files match.` Any `MISMATCH`: do not send; rebuild the bundle.
On a phone with Termux: `sh verify_checksums.sh`.

## Status
- VERIFIED locally: refusal of the old APKs; bundle layout, checksums, both verifiers, tamper detection, changelog
  and version files (with a test harness, since no APK signed with the upload key exists on the build PC yet).
- UNVERIFIED: a bundle from real upload-key APKs (needs the founder's build), the Play Protect wording on each
  Android version, install over an existing install on a real phone.
