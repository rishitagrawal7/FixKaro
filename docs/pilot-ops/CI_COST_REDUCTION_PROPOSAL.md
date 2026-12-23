# CI cost reduction (proposal, for the founder to apply on or after 1 Jan)

Nothing here is active. The proposed file is [ci.yml.proposed](ci.yml.proposed); `.github/workflows/ci.yml` is unchanged.

## Where the minutes go (run #205, green)
Flutter job ~6.5 min (test ~5.5 min), backend ~8.5 min, gitleaks ~10 s: about **15 billed minutes per run** (GitHub
rounds each job up to a whole minute). Today the workflow also runs on `push` to many branches **and** on the pull
request, so a branch in that list with an open PR pays twice.

## What the proposal changes (both variants)
| Change | Saves | Trade-off |
|---|---|---|
| `push` only on `main` (branches are checked by their PR) | the duplicate run | a branch with no PR gets no CI: open a draft PR, or run `scripts\ci\local_evidence.ps1` |
| `concurrency` with cancel-in-progress for PRs | runs replaced by a newer push | `main` runs are never cancelled or dropped from the queue |
| Flutter pinned to 3.50.4 | no surprise "stable" upgrade mid-pilot | upgrade on purpose (change the one line) |
| `cache` / `pub-cache` for Flutter (npm is already cached) | ~30-60 s per run (**UNVERIFIED**) | counts against the 10 GB cache quota |
| `timeout-minutes` per job | a hung job cannot burn hours | raise it if tests grow |
| actions pinned by commit SHA (the ones that get code) | - | update SHAs deliberately |

## The required-check trade-off
- **Workflow-level path filters** (`on.pull_request.paths-ignore`): the workflow does not start, its checks stay
  **Pending**, and a PR with *required* checks **cannot merge**. Do not use them while the checks are required.
- **Job-level `if:`**: a skipped job reports **Success** and does not block merging (GitHub docs, "Control jobs with
  conditions"). That is what variant B uses. The risk is the reverse: a wrong condition shows green without testing.

## Variant A: no skipping (simplest, safest)
Copy the proposed file and delete the `changes` job and every line marked `[B]`. Every PR runs all three jobs.
Savings come only from the duplicate runs, cancellation and caching.

## Variant B: skip the two test jobs on docs-only PRs
Keep the whole file. A small `changes` job (under 1 billed minute) marks a PR docs-only when **every** changed file is
under `docs/` (but not `docs/ops/`, which `backend/tests/ops_price_card.test.ts` reads) or is a top-level `*.md`; then the Flutter and backend jobs are skipped (reported Success). gitleaks
always runs. Safety rules built in: anything that is not a pull request runs everything; if the gate job fails, both test
jobs still run (`!cancelled()` condition).
- A docs-only PR costs ~2 minutes instead of ~15.
- The repo secret-pattern test reads every tracked .md/.yml/.json file, so the same patterns also run in the always-on
  gitleaks job (gitleaks alone does not catch a database URL with a password).
- Limit: a test that starts depending on another file under `docs/` must be added to the exception in the gate (today
  only `docs/ops/` is read by name, found by searching the tests). `ci.yml.proposed` is itself under `docs/`, so editing it alone
  runs no tests.

**Recommendation:** variant B, if docs-only PRs stay as frequent as in December; otherwise A.

## Applying it (5 min)
1. On a branch: copy `docs/pilot-ops/ci.yml.proposed` over `.github/workflows/ci.yml` (variant A: delete the `[B]` lines).
2. Open the PR: it must run all three jobs (it changes a workflow, not docs).
3. Repo Settings → Branches: the required check names are unchanged ("Flutter Analyze & Test", "Backend Migrations &
   Tests", "Secret Scan (gitleaks)"). Do not make "Detect changes" required.
4. Variant B check: open a one-line docs PR; the two test jobs must show "Skipped" and the PR must be mergeable.

Also worth doing: Settings → Billing → set a spending limit alert, so a block is seen before it stops a release.

**Status:** the YAML has not run (Actions is billing-blocked and no YAML linter is installed): treat it as UNVERIFIED.
