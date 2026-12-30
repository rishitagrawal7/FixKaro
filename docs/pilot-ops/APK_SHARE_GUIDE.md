# Sharing the pilot APKs (5-10 workers, 5-10 customers)

Before Play Store. Bundle details and the old APKs that must never be used: [APK_DISTRIBUTION.md](APK_DISTRIBUTION.md).

## 1. Make the release
On a clean `main`, after raising **both** `version:` in `pubspec.yaml` and `kAppVersion` in
`lib/core/config/app_version.dart` (first release: `1.0.0+1` is already set):
```powershell
powershell -ExecutionPolicy Bypass -File scripts\release\make_pilot_release.ps1 -ApiBaseUrl https://staging-api.<domain> -RazorpayKeyId rzp_test_<yours> -ServerEnvChecked -ServerSshKey $HOME\fixkaro-keys\fixkaro-lightsail-fixkaro-staging
```
Result: `build\pilot-release\<version>\` with the APKs and `SHA256SUMS.txt`, plus one line per app in
[RELEASES.md](RELEASES.md). **Commit RELEASES.md through a PR and merge it**: it is the record the next release checks
(until then keep `build\pilot-release`).

**Builds and payment flags.** The cash-only setting is `online_payments_enabled` OFF, which does not affect builds.
While `emergency_disable_payments` is ON (an incident or the D9 drill) the release check refuses every build: end the
incident first with `kill_switch.ps1 -Action resume-payments` (it leaves `online_payments_enabled` OFF when it is OFF).

If `git status` shows
files the build rewrote (`pubspec.lock`, `windows/flutter/...`), restore them with `git checkout -- <file>`.

## 2. Share it
- Two WhatsApp groups: **customers get only `FixKaro-Customer-*.apk`, workers only `FixKaro-Partner-*.apk`.** Attach as
  a *Document*, pin it, and paste its line from `SHA256SUMS.txt` in the message.
- Drive instead: share the file with the named Google accounts only, not "anyone with the link".
- Never a public post or public web page. Delete older APK messages/files when you send a new one.
- Workers: install it for them at onboarding and check the version under Settings > Apps.
- The admin APK (`-IncludeAdmin`) is only for your own phone.

## 3. Install guide (send with the APK)
```
1. FixKaro group se APK download karein. Download only from the FixKaro group.
2. Phone pooche to "Install unknown apps" allow karein. Allow it, install, phir wapas OFF kar dein.
3. APK kholkar "Install" dabayein. Purani app ho to uninstall mat karein. Open the APK and tap Install.
4. Play Protect roke to "More details" > "Install anyway". Sirf tabhi jab APK FixKaro group se ho.
5. Truecaller installed aur signed in ho to 1-tap login; warna OTP. No Truecaller? Use OTP.
6. "App not installed" aaye to install band karein aur humein batayein. Stop and tell us.
```

## 4. Push an update
1. Raise `version:` (both the number and the `+N`) and `kAppVersion` to the same number, merge, run section 1.
2. Share the new APK; old one is installed over (same upload key), nobody uninstalls.
3. To make the apps show an update banner, set `latestAppVersion` (and `storeUrl`) as in section 5.

## 5. Revoke an old build
An APK on a phone cannot be deleted remotely. The app's own version gate blocks it, and only when **all three** hold in
that app's published config: `forceUpdate` is true, `storeUrl` is an `https://` download link, and the phone's version
name is lower than `minAppVersion` (`1.0.1` style; the `+N` number is ignored). The backend does not refuse old
versions; to stop all bookings use `scripts\ops\kill_switch.ps1 -Action stop`.

The Admin content screen has no download-link field, so set the keys with the admin API (needs an ADMIN account).
`CUSTOMER_APP` or `WORKER_APP`, each separately:
```powershell
& {
  $ErrorActionPreference = 'Stop'   # paste the whole block: a failed step must not reach publish
  . .\scripts\ops\ops_common.ps1
  $base = 'https://staging-api.<domain>'; $app = 'CUSTOMER_APP'
  $h = @{ Authorization = "Bearer $(Get-AdminToken $base -Login)" }
  $draft = (Invoke-RestMethod "$base/api/v1/admin/app-configs/$app" -Headers $h).data.draftConfig
  if (-not $draft) { throw 'no draft config came back: nothing was changed' }
  $set = @{ minAppVersion = '1.0.1'; latestAppVersion = '1.0.1'; forceUpdate = $true; storeUrl = 'https://<download link>' }
  foreach ($k in $set.Keys) { $draft | Add-Member -NotePropertyName $k -NotePropertyValue $set[$k] -Force }
  Invoke-RestMethod -Method Post "$base/api/v1/admin/app-configs/$app/draft" -Headers $h -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes((@{ draftConfig = $draft; reason = 'revoke old build' } | ConvertTo-Json -Depth 20)))
  Invoke-RestMethod -Method Post "$base/api/v1/admin/app-configs/$app/publish" -Headers $h -ContentType 'application/json' -Body '{"reason":"revoke old build"}'
}
```
Publish sends the **whole draft** live: first check in Admin that no half-done content is in it. Then open the old build
on one phone: it must show the update screen. Undo: publish again with `forceUpdate = $false`. These commands were
written from the code and have not been run against a server.

## 6. Upload keystore: back up, never lose
Losing it means no phone can be updated without uninstalling.
- Back up: `upload-keystore.jks`, the store password, key alias and key password. SHA-1 must stay
  `AA:D9:3E:2D:FF:83:CD:B5:A4:3B:E9:A4:A8:AA:55:63:47:78:11:AF`.
- Two places: an encrypted USB kept away from the laptop, and a password manager (file as attachment + passwords).
- Never: in git or the repo folder, WhatsApp, email, an unencrypted Drive folder, the server, or chat with anyone
  (AI tools included).
