# Review: `flutter-tests-1` (PR #80, approval amount guard)

| | |
|---|---|
| Head reviewed | `a091415` (not `e80a3f2`: one commit newer) |
| Against | `origin/main` @ `309107d`, the merged tree (4 files) |
| Date | 2026-12-24 |
| Verdict | **MERGE-OK** |

The guard fails closed. Merging it is safer than `main`, which has the inbox filter fix with no guard.

**What the founder will see:** until the server list sends a paise figure, **Approve is disabled on every refund, payout and price request**. Reject works. This is intended (`admin.routes.ts:1382-1393` sends only `amountRupees || 0`).

## Tries to break it

| Case | Result |
|---|---|
| Amount missing, 0, negative, text | blocked, no call |
| `NaN` / `Infinity` paise, `1e307` rupees | blocked, no crash |
| Rupees and paise disagree | blocked |
| Rupees only | blocked (server acts on `amountPaise`) |
| `differencePaise` / `diffPaise` | absolute value used; 0 is blocked |
| Bulk price change (no paise) | blocked |
| Huge but consistent paise | **allowed** (no upper bound; server limits non-founders) |
| Reject on a blocked row | works |
| Governance screen Approve (`admin_governance_view.dart:304`) | not a bypass: separate in-memory list, no money effect |
| Manual request with a non-money `entityType` and `actionType` | approvable, but the server has no paise to move |

## Tests (run on a throwaway copy of the merged tree)

- `test/flutter_gap_tests_2_test.dart`: 13/13 pass. Only this file was run; no full suite, no `flutter analyze`.
- Guard function forced to "no problem": both guard tests **fail**.
- Button left enabled, inner check kept: widget test **fails**.
- Inner check in `_processRequest` removed, button still disabled: tests **pass**, so that second check is untested.

## Follow-ups (none blocks this PR)

1. **Before merging `backend-contracts-1`** (local head `2adba97`; its list mapper, `backend/src/routes/admin.routes.ts:1392-1393`):
   - it builds `amountPaise` from `amountRupees` for manual requests whose stored payload has none (`:1432`), so the app enables Approve while execution reads `payload.amountPaise` (`:1593`, `:1615`) = 0;
   - bulk price change gets `amountPaise: 0`, so the founder can **never** approve it in the app.
2. The server does not enforce this: on `main`, a direct API approve with no amount still runs (`admin.routes.ts:1603-1618` reports executed even if the ledger write failed). Agent 2.
3. A price change card shows only the absolute difference: not the direction or new total (`admin_approval_engine_view.dart:8-16`).

## Money, auth, privacy, scope, secrets

No auth or privacy change. Only `lib/`, `test/`, `docs/`. gitleaks on the branch commits: no leaks.
