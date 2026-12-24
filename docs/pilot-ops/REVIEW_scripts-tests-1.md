# Review: scripts-tests-1 (PR #81, already merged)

- Head: `584a144`. `scripts/` and `deploy/` are identical on `origin/main` @ `aafcf7c`.
- Read-only. Ran the script tests (fakes only) on a throwaway clone of `584a144`. No backend test run.

## Verdict: MERGE-OK

## The 66 deliberate breaks are real (run, not read)

- 66 entries, 66 different, each `find` text matches its file exactly once.
- `mutation_check.sh`, in four shards covering every group that has a break: **66 of 66 caught, 0 survived, 0 not applied**.
- "Caught" needs a non-zero exit **and** the named test printing `NOT OK`, so an unrelated crash does not count.
- The unbroken copy was green first: 177 tests in the four shards, plus 4 in `syntax` and `workflow` (which have no break).
- Not every test has a break that proves it: 181 tests, 66 breaks.

## Can a shim run a real cloud command?

Not that I found.

- Fakes are first on `PATH` (`aws.cmd`, `ssh.cmd`, bash `docker`, `rclone`).
- Cloud scripts pass `--profile fixkaro` and the tests point both AWS config files at a missing path, so even a real CLI would have no credentials.
- This PC has no `aws`, `docker` or `rclone` and no `AWS_*` variables, so the run could not touch a cloud.

## Can a shim hide a real failure? Small gaps, none blocking

| Where | Gap |
|---|---|
| `scripts/ci/run_script_tests.sh:7`, `scripts/tests/lib.sh:43` | "An empty group is a failure" is not true per group: it fails only when a whole test file ran nothing. A group that silently runs no check passes beside others. |
| `scripts/tests/scripts_tests.sh:231`, `:161`; `failclosed_tests.sh:386` | `! changed`, `nodeploy`, `untouched` are also true if the fake was never called. The "control" cases and the breaks cover the ones listed. |
| `scripts/tests/scripts_tests.sh:236` and similar | "Non-zero and nothing changed" also passes when the script fails for an unrelated reason. Add the expected message. |
| `scripts/tests/scripts_tests.sh:225`, `failclosed_tests.sh:367` | `AWS_ACCESS_KEY_ID`, `AWS_SESSION_TOKEN`, `AWS_PROFILE` are not unset. Unset them as a second layer. |
| `scripts/tests/failclosed_tests.sh:42` | The "no `ss` on this PC" case is skipped without a message on a PC that has `ss`. |

The shims work by `PATH` order only: a script changed to call `aws.exe` or `ssh.exe` by full path would skip them.

No CI workflow or other script calls these tests; they run by hand.
