# Pilot monitoring (free, on the one Lightsail box)

Install or update on the server: `sudo bash deploy/staging/monitoring/install_monitoring.sh`
Check now: `sudo bash /usr/local/lib/fixkaro-monitor/monitor.sh --status`

## What it tells you

| when | what |
|---|---|
| within minutes | /health, /ready, containers, restarts, disk, memory, certificate, backup age |
| within minutes | 5xx burst, OTP not sent or refused, failed payment requests (counts from the backend log) |
| within minutes | booking due within 2 hours with no worker after 15 minutes, any SOS (never held back by the hourly cap) (read-only database counts) |
| 21:00 IST | daily digest: what is wrong now and the last 24 hours as counts |
| Monday 10:00 IST | test message, proving the alert path works |

No log line, name or phone number is stored or sent. Thresholds are in `alert.env.example`.

## Turn alerts on (free)

Edit `/etc/fixkaro/alert.env` (`sudo nano`). Empty values are off.
- Telegram: `TELEGRAM_BOT_TOKEN`, `TELEGRAM_CHAT_ID` (recommended).
- Email: `SMTP_URL`, `SMTP_USER`, `SMTP_PASSWORD`, `ALERT_EMAIL_FROM`, `ALERT_EMAIL_TO`.
- WhatsApp is not included: the official API is paid, and free relays see your messages.
- **The box cannot report its own death.** Set `HEARTBEAT_URL` to a free dead-man check (for example healthchecks.io),
  or point a free uptime service at `https://staging-api.<domain>/health`.

Log rotation: the installer's logrotate rule, and Docker's 20 MB x 5 per container.

## Not covered: needs app changes

The 8 pilot-health stop triggers still need an admin sign-in: run `scripts/ops/pilot_daily.ps1` daily.
These events leave no trace the server can count (TEST_GAP_AUDIT.md section 4).

**Prompt for Agent 2 (backend):**
> From latest origin/main, one regression test per item, no schema change without approval. See TEST_GAP_AUDIT.md
> section 4, items 1, 3-11, 13-15. First: (1) worker SOS provider must not report delivered when nothing is sent;
> (3) keep a countable record when an OTP SMS fails; (4) log push failures and unconfigured push; (5, 6) warn when a
> booking reaches no worker; (15) scheduler heartbeat. Log each as one fixed message with ids only, never phone or name,
> and list the exact messages so deploy/staging/monitoring/monitor.sh can count them. Also stop logging the raw phone
> in auth.controller.ts.

**Prompt for Agent 1 (Flutter admin):**
> From latest origin/main, with widget tests. Show pilot-health triggers on the admin dashboard with auto-refresh, and
> make a new SOS visible without reopening the screen. Use existing endpoints only; list any that are missing.
