# Review: backend-admin-s0 @ `511e504`

Base `aafcf7c`, 2026-12-24. Read-only: **no tests run, CI not run**. "Fails without the fix" is judged by reading the code.

## Verdict: MERGE-OK

No schema change. No money path touched. gitleaks on `origin/main..511e504`: no leaks.

## Tried to break

| Attack | Result |
|---|---|
| Create a founder over HTTP | No route; only the server command |
| Run it unattended, key into a log | Refused without a TTY (`src/cli/first-admin.ts`) |
| Turn a customer or partner into admin | Refused (`first-admin.service.ts:62`) |
| Overwrite a working admin's password | Refused (`:62`) |
| Revive a switched-off account | Refused |
| Two runs at once | Advisory lock, re-check inside the transaction |
| Wrong code or short password | Nothing saved |
| Secret or password in the audit row | Not there (tested) |
| Production CORS with `*` or localhost | Refused; only listed origins (`src/app.ts:196-216`) |
| Web headers missing from preflight | The device, step-up and idempotency headers the app sends are listed (`app.ts:214-230`) |

## Would the tests fail without the fix?

- Header and production-localhost CORS tests: yes.
- `assign-super-admin` test: yes (the old script never says "interactive terminal").
- First-admin tests: yes, trivially (the service did not exist). They do check TOTP at login.

## Small notes (not blockers)

1. `first-admin.service.ts:62`: an active STAFF account with no password yet is promoted to super admin if its number is typed by mistake.
2. `cli/first-admin.ts:55`: the code just used cannot be used again; say "wait for the next code" before sign-in.
3. `cli/first-admin.ts:54`: the screen clear may leave the key in terminal scrollback.
4. `app.ts:232`: `Retry-After` is not exposed, so web apps on another host cannot read the wait time (same on main).
5. `first_admin_cli_real_db.test.ts`: one test locks every admin row (rolled back) on the shared test database.
6. `assign-super-admin.ts` now ignores a phone argument; old notes in `docs/pilot-ops` still describe the old two-step method.
