# OTP SMS through MSG91

The backend calls MSG91's Flow API (`POST https://control.msg91.com/api/v5/flow`, header `authkey`),
as documented at <https://docs.msg91.com/sms/send-sms> (page dated 29 Oct 2026).
**Tested only with mocked HTTP. No real SMS has been sent.**

## Before you fill anything (your steps)

1. Register your business on a DLT portal (Jio, Airtel, Vi…): you get a **principal entity ID**.
2. Register the **sender ID** (6 letters) and the **OTP message template** there: you get a **DLT template ID**.
3. In MSG91, create the SMS template with exactly the approved text, using `##OTP##` for the code, and link
   the sender ID and DLT IDs to it. MSG91 gives a **template id**.
4. Create an **authkey** in MSG91.

## Env vars you fill (server env only, never in git)

| Variable | Value |
|---|---|
| `SMS_PROVIDER` | `production` |
| `SMS_ADAPTER` | `msg91` |
| `SMS_API_KEY` | MSG91 authkey |
| `SMS_TEMPLATE_ID` | MSG91 template id |
| `SMS_SENDER_ID` | your registered sender ID |
| `SMS_DLT_ENTITY_ID` | DLT principal entity ID |
| `SMS_DLT_TEMPLATE_ID` | DLT template ID |
| `SMS_OTP_VARIABLE` | variable name in the template; default `OTP` |
| `SMS_API_URL` | leave unset (default is the URL above; must be https) |

Production refuses to start if any of the first seven is missing or if `SMS_ADAPTER` is `gateway`.
MSG91 takes the sender ID and DLT IDs from the template, not from the request; the backend requires them in
env so that an unregistered setup cannot go live.

## Staging and local

Staging uses the stand-in gateway (`deploy/staging/sms-stub.mjs`). `docker-compose.yml` forces
`SMS_PROVIDER=production`, `DEPLOY_ENV=staging` and `SMS_GATEWAY_URL` (the stub). It does **not** set `SMS_ADAPTER`:
that comes from `deploy/staging/staging.env` (`SMS_ADAPTER=gateway` in `staging.env.example`; the backend default is
also `gateway`). With `gateway`, codes go to the stub and never reach a phone, so **real users cannot sign in by OTP**.

For a real-user pilot on the same stack, set in `staging.env`: `SMS_ADAPTER=msg91`, `SMS_API_KEY` = the MSG91 authkey,
and the four `SMS_*` IDs above. `bootstrap_server.sh --mode pilot` asks for them and refuses to finish without them.
(`DEPLOY_ENV=staging` stays, so the production guard does not force msg91 by itself: the bootstrap check does.)
Local development uses `SMS_PROVIDER=dev` or `dev_test`.

## First live test

One number each on Jio, Airtel and Vi. Check delivery in MSG91's SMS logs, not only the app: an accepted
request can still be dropped by the operator if the text differs from the registered template.
