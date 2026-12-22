# YouPI controlled pilot runbook

Cash on service stays the default. UPI through YouPI is an extra choice, capped, and can be switched off at once.

## Before you switch it on (your job)
The assessment (`YOUPI_PG_ASSESSMENT.md`) lists open risks the code cannot remove. Get these first:
- Bank's written OK to confirm payments from SMS/e-mail alerts, and a merchant (P2M) UPI ID on a current account.
- Lawyer and CA answers (assessment, section 10) and a written licence for YouPI.
- `go_nogo` passes with UPI still **off** (the release preflight expects `payment_youpi_enabled` to be off).

## Server settings (environment only, never in the repo)
| Name | Meaning |
|---|---|
| `YOUPI_PILOT_ACK=true` | You accept real money through YouPI. Without it the server refuses to start with YouPI settings. |
| `YOUPI_BASE_URL` | https address of your YouPI server |
| `YOUPI_MERCHANT_ID`, `YOUPI_MERCHANT_KEY` | From YouPI |
| `YOUPI_WEBHOOK_SECRET` | 32+ random characters, same value in YouPI and on the observer machine |
| `YOUPI_MERCHANT_VPA` | The UPI ID customers pay; shown on the payment screen |
| `YOUPI_MAX_PAISE` | Per-booking cap, default `100000` (₹1,000) |
| `YOUPI_DAILY_CAP_PAISE` | Daily cap (India time), default `2000000` (₹20,000) |
| `YOUPI_HEARTBEAT_MINUTES` | Silence before UPI hides, default `10` |

Then run the database migration (`npx prisma migrate deploy`), and turn on **App Control → YouPI UPI (pilot)**.

In YouPI, point the webhook to `https://<api>/api/v1/payments/youpi/webhook`.

## Observer heartbeat
On the machine that runs the observer, every minute:

```
node backend/scripts/youpi_heartbeat.mjs
```

It needs `FIXKARO_API_URL`, `YOUPI_WEBHOOK_SECRET` and `YOUPI_OBSERVER_HEALTH_URL`.
It sends only while that health address answers OK, so choose one that fails when the observer phone is offline
or has lost SMS/Gmail access. Test it once: switch the phone off and check that UPI disappears within 10 minutes.

## Every day (Money Hub → Refunds → UPI pilot)
1. Morning: the red "observer is silent" strip is not showing; "Last observer heartbeat" is recent.
2. Send ₹1 to the merchant UPI ID from your own phone and see that the observer picks up the alert.
3. Payments waiting: for each, look for the credit in the **bank app**. If it is there, press **Enter UTR** and type
   the UTR, the exact amount and the payer's UPI ID. Tick "late payment" only for an expired one.
4. Evening: download the bank statement as CSV, open it, paste it into **Upload and match**.
5. Press **Daily report**. Clear every line:
   - *Payment not on the statement*: check the bank app. If the money never came, stop (see below).
   - *Bank credit with no payment*: find the customer (amount, time, UTR). Confirm their payment or send it back.
     Credits that have nothing to do with FixKaro can be ignored.
6. Pay every refund owed (below).

## Refunds (always by hand)
- A cancelled paid booking appears under **Money Hub → Cash refunds** as "Owed". For any other refund, press
  **Record refund owed** with the booking number.
- Send the money from the bank app to the payer's UPI ID, then **Mark paid** with the date and UTR. It cannot be marked twice.
- An admin override that cancels or lowers the price lists only the **UPI** money to return. If cash was also
  taken, record and return that yourself.
- Pay within 2 working days and tell the customer.

## Stop triggers (kill switch first, then look)
- One booking confirmed without the money in the bank.
- Any bank query, hold or freeze on the account.
- An unmatched payment or credit older than 48 hours.
- More than 2 in 100 payments needing manual handling.
- Observer silent for over 30 minutes in business hours, twice in a week.
- A customer complaint of money taken with no booking that you cannot trace the same day.

## Kill switch
**Money Hub → UPI pilot → Turn UPI off now** (or App Control, or set the flag off). It works on the next request:
UPI disappears, and observer messages stop confirming bookings. Cash and everything else keep working.
You can still confirm money already received with **Enter UTR**. To switch back on, use App Control.
