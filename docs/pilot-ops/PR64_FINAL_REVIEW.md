# PR #64 final-head review (`3cb2191`, scripts and deploy)

| | |
|---|---|
| Date | 2026-12-24 |
| Scope | `deploy/staging/**`, `scripts/{ci,cloud,dev,ops,release,staging}` diff `baa3180...3cb2191` |
| Method | Static reading only. `scripts/tests/failclosed_tests.sh` was not run. No server, cloud or CI run |
| PR state | Already merged into `main` (`12c8010`) before this review |

## Verdict: MERGE-OK

No P0 or P1 regression found in the PR. Four P2 gaps below (R1-R4) need a follow-up; since it is merged, nothing is blocked. R5 is older than this PR but matters for the pilot go/no-go.

## Findings

| ID | Sev | File:line or place | Problem | How to break it | Fix (owner Agent 3) |
|---|---|---|---|---|---|
| R1 | P2 | `scripts/release/go_nogo.ps1`, final block; `build_all.ps1` | `-ExpectMode staging` prints "NOT for real users" but exits 0, the same code as a real GO | Any wrapper that reads only the exit code treats a staging GO as a release sign-off | Exit 2 for staging mode |
| R2 | P2 | `deploy/staging/server_env_check.sh`, `--proof` block | "Stale container" is judged by `staging.env` **mtime** | `mv` or `cp -p` an older saved copy over `staging.env`: the file keeps its old time, the proof passes, the container still runs other values | Compare with ctime (`stat -c %Z`) as well |
| R3 | P2 | `server_env_check.sh` proof line; `preflight_release.ps1` PASS text | `commit=` is the **checkout** HEAD, not the running image | Kill `deploy_update.sh` after checkout: preflight reports the new commit while the old image serves | Compare the running image with `DEPLOYED_IMAGE` for that commit; else print "commit not proven" and fail |
| R4 | P2 | `deploy/staging/deploy_update.sh`, "already running ... not proven" path | Redeploying the current commit overwrites `PREV_COMMIT` with itself | First re-run on a state file without `DEPLOYED_IMAGE`, or while backend is briefly unhealthy: a bare `rollback.sh` then "rolls back" to the same version. The older tag still exists for `--to` | When `NEW_COMMIT` equals HEAD, keep the recorded `PREV_COMMIT`/`PREV_IMAGE` |
| R5 | P1 for the pilot (not caused by this PR) | `scripts/staging/smoke.sh` and `smoke.ps1`, CORS preflight | Asks only for `authorization,content-type`. The apps also send `x-device-id`, `x-device-label`, `x-step-up-proof` | Today: smoke and `go_nogo` pass while the **admin web** cannot call the API (audit A-01) | Request those headers in the preflight and require them in `Access-Control-Allow-Headers`. Merge with or after the A-01 backend fix |

## Claims tried and held

| Claim | Result |
|---|---|
| Exit 3 stays on re-run | Held: the already-deployed path re-runs smoke and returns 3 on any non-zero or unfinished run. No repo caller treats 3 as success |
| Killed deploy is not "nothing to deploy" | Held: needs recorded commit, `RESULT=deployed`, same image, healthy and ready |
| `-ServerEnvChecked` cannot be faked from the laptop | Held: one-time code, exact proof line, server's own API host and mode, strict SSH host key, strict URL (no user or path) |
| Without `-ServerEnvChecked` never READY | Held: SKIP gives exit 2 and `go_nogo` turns that into NO-GO |
| A full `staging.env` is refused on the PC | Held: any key outside the four non-secret ones fails; the lines are not printed |
| No secret printed | No path found. Server checks print counts, modes and names of checks; only `FAIL` lines are echoed to the laptop; `budget_alert.ps1` prints the alert e-mail you pass to it |
| Dry-run changes nothing | Held: `Invoke-AwsChange` runs only after `-Apply` and `Enable-Changes`. **Read** calls (`sts`, `get-*`, `describe-*`) do reach AWS without `-Apply`, by design |
| Success only after reading back (`-Apply`) | Held for static IP, snapshots, deletion, budget alerts |
| Scans that did not run are not PASS | Held in `image_checks.sh`, `local_evidence.ps1`, smoke, kill switch, daily check |

## Not checked

Runtime behaviour on Linux or Windows, real TLS, real AWS answers, the fail-closed test script, and the Flutter and `lib/` changes that were also in this PR.
