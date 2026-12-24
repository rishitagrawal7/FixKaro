# Supply chain, uploads and server hardening audit

2026-12-25, `main` 919ac48. Read-only: code reading, `npm audit --omit=dev` on a temp copy of the lock, OSV and pub.dev queries. No backend test, script, Docker or server check; CI not run.

**P0: 0 · P1: 4 · P2: 23.** Same rows: `SUPPLY_CHAIN_AUDIT.csv`.

Fix order: U-01, U-02, U-04, U-03, then H-01, H-02/H-08, H-05/H-06.

## P1 (uploads)

### U-01 P1 · Agent 2 · Open, new
- Where: `backend/src/utils/storage-urls.ts:97-100; app.ts:135,468-473`
- Any own-bucket URL in any JSON reply is signed, also with no sign-in: the 404 message echoes the URL and x-request-id is echoed. An old KYC/home/avatar link can be renewed for ever. Disproof: needs the exact path (random UUID), so not P0; no sign-in or status check found.
- Fix: Sign only when request.user is set and status < 400; do not echo the URL; accept x-request-id only if ^[A-Za-z0-9_-]{1,64}$.
- Test: Both requests with no token return no X-Goog-Signature.

### U-02 P1 · Agent 2 · Open, new
- Where: `backend/src/controllers/workers-360.controller.ts:141-199; routes/admin.routes.ts:164,476-478`
- Workers-360 returns KYC documentUrl (then signed). STAFF has workers:view but not workers:kyc; FINANCE is let through for view. Disproof: only the module guard applies; publicKycDocument masks the number, not the URL.
- Fix: Drop documentUrl unless the caller has workers:kyc; audit-log reads that include it.
- Test: STAFF and FINANCE tokens get no documentUrl.

### U-03 P1 · Agent 2 · Open, known (privacy audit)
- Where: `backend/src/services/account-erasure.service.ts:116-148`
- Erasure deletes only files still referenced in the database: re-picked or unsubmitted KYC images, replaced avatars and unattached photos stay. Disproof: retry job only retries recorded URLs; no prefix cleanup or lifecycle rule found in repo (live bucket not checked).
- Fix: Delete <folder>/<userId>/ for every upload folder; delete the old file on replace.
- Test: Upload two KYC files, submit one, erase: both gone.

### U-04 P1 · Agent 2 (server), Agent 1 (app) · Open
- Where: `backend/src/routes/upload.routes.ts:84; lib/features/booking/data/review_photo_upload_service.dart:35,51`
- Server stores raw bytes (no EXIF handling). Review and avatar uploads, web, and fallbacks can keep GPS. Disproof: resizing keeps GPS tags; newer Android may redact (not device tested).
- Fix: Strip metadata on the server (apply orientation first); use bytesForUpload for review and avatar.
- Test: JPEG with GPS is stored without GPS.

## P2: uploads

| ID | Owner | Status | Where | Finding | Fix | Test |
|---|---|---|---|---|---|---|
| U-05 | Agent 2 | Open, known SR-14 | `backend/src/controllers/worker.controller.ts:88,100,2543,3861,5387,5812` | External URLs accepted as avatar, KYC, certificate, chat and job proof. | One check: own bucket, right folder, uploader is the caller. | External URL gets 400 (step33 tests must change). |
| U-06 | Agent 2 | Open | `backend/src/utils/storage-urls.ts:60-72` | Only the uploader is checked, so another booking's photo can be reused as job proof. | Require worker-proof/<userId>/<bookingId>/. | Booking A file on booking B gets 400. |
| U-07 | Agent 2 | Open | `backend/src/utils/file-upload.ts:10-34` | Content check is magic bytes only; any RIFF passes as WebP. | Check WEBP at bytes 8-11; re-encode images. | RIFF WAVE gets 415. |
| U-08 | Agent 2 | Open | `backend/src/services/file-storage.service.ts:33-63` | Signed links set no attachment disposition or cache headers. | Attachment for PDFs; cacheControl private, no-store. | Signed PDF URL has the disposition. |
| U-09 | Agent 2 | Open | `backend/src/routes/upload.routes.ts:46,69-78` | No daily quota; unattached files are never removed. | Daily cap, booking status check, 24 h cleanup. | Over the cap gets 429. |
| U-10 | Agent 2 | Open | `backend/src/controllers/booking.controller.ts:1041-1086` | POST /bookings/upload-photo says success and stores nothing. | Remove or 410. | Returns 410/404. |

## P2: dependencies

| ID | Owner | Status | Where | Finding | Fix | Test |
|---|---|---|---|---|---|---|
| D-01 | Agent 2 | Open | `backend/package.json: zod ^3.24.2 (locked 3.25.76)` | npm audit HIGH GHSA-mrhx-c7xc-m3w5 (memory use on oversized constrained collections). Rated P2 here: request bodies are capped at 1 MB; exploit not tried. | Upgrade to zod >= 4.6.6 (major: its own PR). | npm audit --omit=dev clean; full backend suite. |
| D-02 | Agent 2 | Open | `backend/package-lock.json: semver (transitive)` | npm audit moderate ReDoS GHSA-rfgr-cjwv-66j6. | npm audit fix (lock only). | npm audit --omit=dev. |
| D-03 | Agent 1 | Open | `pubspec.yaml:35` | intl: any (the lock holds 0.20.2). | intl: ^0.20.2. | flutter pub get leaves the lock unchanged. |
| D-04 | Agent 1 | Watch | `pubspec.lock: truecaller_sdk 1.2.0, qr_flutter 4.1.0` | truecaller_sdk is little used (59 likes) and last released 2025-11; qr_flutter last released 2023-05. No known advisory. Firebase and connectivity_plus are one or more majors behind. | Review before each release; upgrade majors after pilot. | OSV query on pubspec.lock. |

## P2: server and CI

| ID | Owner | Status | Where | Finding | Fix | Test |
|---|---|---|---|---|---|---|
| H-01 | Agent 3 | Open (old D-03, part D-02) | `deploy/staging/backup.sh:40-55,72` | Main bucket dumps are not client-side encrypted and the default key can delete them; off-site age copy is optional. Disproof of P1: daily snapshots and a separate prune key are supported. | age-encrypt before s3 cp (change restore-test.sh too); go/no-go fails without off-site; versioning or prune key. | Fake aws receives an age file. |
| H-02 | Agent 2 (Dockerfile), Agent 3 | Open | `backend/Dockerfile:5,22; deploy/staging/docker-compose.yml:15,33,63,79,134` | Images use moving tags and deploys never pull newer ones. | Pin tag@sha256; monthly bump; pull in deploy. | Script fails on an image without digest. |
| H-03 | Agent 3 | Open | `backend/deployment/nginx.conf:91-179` | Unused production stack has no security headers on admin/customer sites. P1 if ever deployed. | Delete the stack (keep entrypoint.sh) or copy the Caddy headers. | curl -I shows headers. |
| H-04 | Agent 3 + Agent 2 | Open, needs founder approval (DB) | `deploy/staging/docker-compose.yml:48,111` | Backend connects as the Postgres superuser. Disproof of P1: no raw unsafe queries, port not published. | Non-superuser runtime role; owner role for migrate/restore. | rolsuper is false for the app. |
| H-05 | Agent 3 | Open | `deploy/staging/Caddyfile:50-61` | No body limit, timeouts or global rate limit at the edge. | request_body max_size 6MB, read timeouts, global limiter in backend. | 7 MB POST gets 413. |
| H-06 | Agent 3 | Open | `deploy/staging/docker-compose.yml` | No memory/pid limits or cap_drop; Caddy and sms-stub run as root. | Limits, no-new-privileges, drop capabilities, non-root stub. | image_checks inspects them. |
| H-07 | Agent 3 | Open | `deploy/staging/bootstrap_server.sh:290; docker-compose.yml:84,103` | Pilot mode also gives the real MSG91 key to the SMS stub. | Separate stub key; stub only in staging profile. | Pilot config lists no sms-stub. |
| H-08 | Agent 3 | Open | `.github/workflows/ci.yml:18,56,77,82` | Actions pinned by tag; gitleaks download not checksummed. Token is read-only. | Pin SHAs, sha256sum -c, persist-credentials false. | Script fails on unpinned uses. |
| H-09 | Agent 3 | Open | `deploy/staging/bootstrap_server.sh:155-161` | No reboot after kernel updates; Docker origin not auto-updated. | Set reboot time or alert on reboot-required; add origin. | unattended-upgrade --dry-run. |
| H-10 | Agent 3 | Open | `deploy/staging/bootstrap_server.sh:138; docs/pilot-ops/FOUNDER_STEP_BY_STEP.md:121` | sshd settings never set or checked; a guide leaves port 22 unrestricted. | sshd drop-in (no passwords, no root); fix guides incl IPv6. | go/no-go reads sshd -T. |
| H-11 | Agent 2 | Open (old D-06) | `backend/Dockerfile:14,36,40-41` | Runtime image has dev dependencies, src and all scripts, incl a test-admin script with no env guard. | Ship only needed scripts, prune dev deps. | image_checks rejects them. |
| H-12 | Agent 3 | Open | `deploy/staging/docker-compose.yml:21-22` | pg-certs runs apk add on every start, so Postgres needs internet to start. | Install only when the cert is missing. | Runs with --network none. |
| H-13 | Agent 3 | Open | `backend/deployment/nginx.conf:9-13` | Unused stack logs raw URLs (phones in query) with no rotation. | Delete with H-03, or log $uri and rotate. | Phone in query not in log. |

## Checked and fine

- **Advisories:** OSV shows none for the 142 hosted Flutter packages in `pubspec.lock`. npm audit (production) shows only D-01 and D-02.
- **Licences:** backend production packages are MIT, Apache-2.0, BSD or ISC. Flutter packages are BSD, MIT or Apache, plus four Linux-only MPL-2.0 ones (file-level copyleft). Commercial terms of the Razorpay, Truecaller and Google Maps services are **UNVERIFIED**.
- **Permissions:** the app and Flutter plugin manifests ask for location, camera (customer; removed for worker and admin, but `mobile_scanner` declares it), notifications and, for workers, a location foreground service. No contacts or SMS. The merged release manifest, including native SDK manifests, was **not built or checked**: run `aapt dump permissions` on each APK.
- **Uploads:** bucket rules deny client access; server names files with random IDs; no path traversal found; attaching another user's file gets 403; links last 15 minutes (but see U-01). **LA-01 is fixed on main** (it concerns deploy file permissions; never run on Ubuntu).
- **Server:** only 80/443 public in staging; Postgres and Redis not published; backend container non-root; Caddy sites send HSTS, CSP and frame protection; CORS is an exact list; proxy trust is one hop; container logs rotate; secrets generated on the server with mode 600; no real credential found in compose, Dockerfile, workflows or scripts.
- **Fixed since earlier reviews:** D-02 (bucket retention), D-04, D-13, LA-07, LA-08, D-09.

**Not checked:** live bucket IAM and versioning, live firewall and sshd, deployed Firebase rules.
