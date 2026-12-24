# Partial review: `backend-journey-1` (first admin, account deletion)

| | |
|---|---|
| Head reviewed | `7449c81` |
| Against | `origin/main` @ `309107d` (merges without conflict) |
| Date | 2026-12-24 |
| Verdict (these two parts only) | **MERGE-OK** |

**Not reviewed:** the branch's Money Hub refund limit and approval execution changes. This is not a verdict on the whole branch.
**Not run:** backend tests (they need a real database), so "tests fail without the fix" is **not checked**.

## First admin (LA-02)

| Check | Result |
|---|---|
| Server only | yes: CLI `npm run admin:first`, no HTTP route (`first-admin.service.ts:2-3`) |
| TOTP | code verified before anything is saved; stored encrypted; same key as login, which then requires a code |
| Idempotent | second run: `ADMIN_EXISTS`; `--add-another` on a working admin: `PHONE_IN_USE` |
| Transactional | one transaction with advisory lock 1004 |
| Takeover | refuses customers, workers, deactivated accounts and admins with a password |
| Secrets | password hidden, not logged. The **authenticator key is printed once** by design (TTY required) |

Notes (`backend/src/cli/first-admin.ts`):
- `:54`: clearing the screen may not clear SSH or terminal scrollback. Close the terminal after enrolment.
- `:63`: the raw error message is printed; a Prisma error can echo query data (password hash).

## Account deletion

Rows are now changed in one transaction and files deleted only after it commits; failed files are kept and retried every cycle. The `409` "files already gone" case is no longer needed.

Follow-ups (`backend/src/services/`), none blocking:
1. `file-storage.service.ts:102` and `:107`: with no bucket, or an unknown URL, delete returns quietly, so `account-erasure.service.ts:164` marks the files deleted. Confirm `FIREBASE_STORAGE_BUCKET` is set before real users.
2. `account-erasure.service.ts:171`: oldest 50 records first; 50 that always fail would starve newer ones.
3. `account-erasure.service.ts:348`: private file URLs sit in `audit_logs` until deleted.
4. `account-erasure.service.ts:225`: rate-limit rows are removed, so delete and sign up again resets that number's OTP limits.

## Scope, secrets

gitleaks on the branch commits: no leaks.

## For the next reviews

- `origin/backend-admin-s0` does **not** contain this first-admin code; the local branch (`8e7b096`) does. Push it before `review backend-admin-s0 at <sha>`.
- `backend-contracts-1` is not on origin.
