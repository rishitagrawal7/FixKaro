# Launch gates

The 22 gates from the 24 Dec reading of `main` (`GATES_ON_MAIN.md`), plus two admin-account checks.
`scripts/release/go_nogo.ps1` runs the AUTO ones (`launch_gates.ps1`, GET/OPTIONS only) and lists the rest as MANUAL.
MANUAL never turns a run into NO-GO: **you** must tick it. **Pilot = YES** means it blocks a cash pilot.

| # | Gate | Check | Pilot | How to check by hand, and the doc |
|---|---|---|---|---|
| 1 | First admin | MANUAL | YES | Sign in to the admin web as the first admin and open Staff. `docs/ADMIN_RUNBOOK.md` |
| 2 | Admin web CORS | AUTO (URL) | YES | `-AdminUrl`; `docs/pilot-ops/SERVER_RUNBOOK_MIN.md` |
| 3 | Approval amount guard | AUTO (repo) | no | Build the admin web from the checked commit |
| 4 | Verify with Gateway | MANUAL | no | Never press it. `docs/ADMIN_RUNBOOK.md` |
| 5 | Refund founder limit | MANUAL | no | Do not approve large refunds in Money Hub. `docs/ADMIN_RUNBOOK.md` |
| 6 | Worker appointment time | MANUAL | no | One booking on a real phone. `docs/pilot-ops/REAL_PHONE_TEST_PLAN.md` |
| 7 | Unclaimed-booking alert | MANUAL | no | Watch Bookings by hand. `docs/pilot-ops/LAUNCH_DAY_RUNBOOK.md` |
| 8 | Reassign / unassign | MANUAL | YES | Reassign and unassign a test booking. `docs/pilot-ops/REAL_PHONE_TEST_PLAN.md` |
| 9 | Cancel after arrival | MANUAL | YES | Try to cancel after "arrived": it must be refused. `docs/pilot-ops/REAL_PHONE_TEST_PLAN.md` |
| 10 | Account deletion | MANUAL | YES | Delete a test account on staging. `docs/PLAY_STORE_CHECKLIST.md` |
| 11 | 18+ and consent withdrawal | MANUAL | no | `docs/public-launch/LEGAL_COMPLIANCE_CHECKLIST.md` |
| 12 | Personal data in logs | MANUAL | no | Fix before public launch. `docs/public-launch/LEGAL_COMPLIANCE_CHECKLIST.md` |
| 13 | FCM keys (job alerts) | AUTO (server env check) | no | `-ServerEnvChecked`; until set, phone the partner. `docs/pilot-ops/LAUNCH_DAY_RUNBOOK.md` |
| 14 | SOS honesty | MANUAL | no | Press SOS on a test phone and read the message. `docs/pilot-ops/REAL_PHONE_TEST_PLAN.md` |
| 15 | Truecaller button on cold start | MANUAL | no | Flag stays off until tested on a phone. `docs/TRUECALLER_SETUP.md` |
| 16 | Update check | AUTO (URL) | no | forceUpdate needs an https storeUrl. A database fault can hide the published config behind the defaults: confirm it in the admin web. `docs/PLAY_STORE_CHECKLIST.md` |
| 17 | Copy P0s | MANUAL | YES | Read the app and web text: no police/background-check or GST claims. `docs/LAUNCH_CHECKLIST.md` |
| 18 | Payout/earnings zero states | MANUAL | no | Open Earnings offline on a test phone. `docs/pilot-ops/REAL_PHONE_TEST_PLAN.md` |
| 19 | Price change apply/audit | MANUAL | no | Do not adjust prices. `docs/ADMIN_RUNBOOK.md` |
| 20 | Paid bill lowered | MANUAL | no | Never lower a paid bill. `docs/ADMIN_RUNBOOK.md` |
| 21 | Monitoring and alerts | MANUAL | no | `monitor.sh --status` on the server. `docs/pilot-ops/OBSERVABILITY.md` |
| 22 | Scripts fail closed | MANUAL | no | `bash scripts/ci/run_script_tests.sh` on this PC |

## Extra checks (not among the 22)

| Check | Needs |
|---|---|
| Truecaller flag OFF until the phone test (part of gate 15) | URL; `-TruecallerPhoneTested` after the test |
| Admin authenticator (TOTP) enrolled | `-AskAdminToken` (only the admin whose token you paste) |
| No active STAFF/OPS or custom-role accounts (pilot mode) | `-AskAdminToken` |

`-AskAdminToken` asks for an admin web access token (hidden, valid 15 minutes). Without it both checks are
NOT CHECKED and there is no GO.
