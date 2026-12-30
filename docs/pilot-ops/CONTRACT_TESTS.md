# Contract tests (app ↔ server fields)

Fixtures are hand-written copies of what the backend really sends. They do not update themselves: a backend
change that renames or removes a field stays green until someone updates the fixture.

| App | Fixtures | Test |
|---|---|---|
| Customer (mobile + web) | `test/fixtures/contract/customer/` | `test/contract_customer_test.dart` |
| Worker | `test/fixtures/contract/worker/` | `test/contract_worker_test.dart` |
| Admin | `test/fixtures/contract/admin/` | `test/contract_admin_test.dart` |

Run: `flutter test test/contract_customer_test.dart test/contract_worker_test.dart test/contract_admin_test.dart`

## When the backend changes a route

1. Find what changed: `git diff <old>..origin/main -- backend/src/routes backend/src/controllers backend/src/services backend/prisma/schema.prisma`
2. For each changed route the app calls, open its fixture and copy the new response from the handler: field
   names, nesting, null cases, enum values from `schema.prisma`. Money stays in integer paise.
3. Changed validator (zod schema or manual checks): update the request-body assertion in the same test.
4. New endpoint used by an app: add one JSON file and one test.
5. Run the three tests. A failure means the app and server disagree: fix the app, or raise it with the backend
   owner. Never edit a fixture only to make a test pass.

## Rules

- Only fields the server really sends; no invented ones.
- Keep a null, an empty list and an unknown enum case where the server can produce them.
- A missing amount must show "not available", never ₹0 or a guess.
- No real customer data, phone numbers or tokens in fixtures.
