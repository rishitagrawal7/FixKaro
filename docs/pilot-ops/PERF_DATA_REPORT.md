# Cheap phone, patchy 3G: what changed and what to measure

## Before → after (from the code and widget tests)

"Calls per minute" assumes the network answers at once. On slow 3G the new timer waits for the
reply before counting again, so it is lower still. Booking tracking makes 3 calls per poll (status,
booking, extra-work quotes), or 4 once an extra-work quote is approved.

| Screen | Screen in front | App in background: before → after | Under another full page: before → after |
|---|---|---|---|
| Customer booking tracking | 18–24/min (same) | 18–24 → 0 | 18–24 → 0 |
| Customer tracking sheet | 6/min (same) | 6 → 0 | 6 → 0 |
| Customer chat | 4–30/min (same) | 4–30 → 0 | 4–30 → 0 |
| Web chat / web tracking (hidden tab) | 7.5 / 18–24 per min | → 0 | → 0 |
| Admin live ops / system health | 2 / 4 per min | → 0 | → 0 |
| Worker job list | every 25 s | already 0 | unchanged (new offers must still alert) |

- **Payload fields:** unchanged. Trimming them needs the server (below).
- **Rebuilds:** tracking screen, 30 s of polls that bring nothing new: 0 rebuilds of the screen body. Worker dashboard with an offer
  countdown: 0 dashboard rebuilds (only the offer card ticks). Tracking sheet countdown: redraws the
  waiting card only, not the map. Web booking details: once a minute instead of every second.
- **Long lists:** 500 worker jobs builds fewer than 20 rows. A 500-row admin report builds 50 rows with
  Previous/Next. Worker reviews build as you scroll. Customer notifications are capped at 60 by the server.
- **Photos:** already shrunk on the phone. The temporary compressed copy is now deleted after upload;
  ID documents keep more quality; a failed job photo has a Retry button (no second photo needed).
- **Battery:** GPS runs only for an "on the way" job. Fixed: if the job ended while the first GPS fix was
  still being read, live location could start anyway and stay on.
- **Caching:** none added. Amounts and job status always come from the server.

## Measure on a real 2–3 GB phone (release build)

Use one phone, mobile data only, set to "3G only" where the phone allows it.

| What | How | Good | Look into it |
|---|---|---|---|
| Start time | Force stop, then film the tap on the icon until the first screen can be used. Do it 3 times, take the middle one | under 4 s | over 6 s |
| Scroll | Developer options → Profile HWUI rendering → on screen as bars. Scroll home, bookings, worker jobs | bars mostly under the green line | tall spikes on every scroll |
| Memory | Settings → Developer options → Running services (or Memory) after 5 minutes of use | under 300 MB | over 450 MB, or the app restarts after using the camera |
| Data, one booking | Settings → Apps → FixKaro → Mobile data: note the number, do one full booking (book → track → chat → photo → pay), note again. Customer and worker phones separately | under 5 MB each | over 15 MB |
| Background data | Open tracking, press Home, wait 10 minutes, check data again | no real change | grows by 0.5 MB or more |
| Battery | Worker phone: one job from "on the way" to complete, then 30 minutes idle. Settings → Battery | location notification gone after arrival | notification stays, or FixKaro tops the list while idle |

## Needs the server (not done here)

- Chat: `GET /api/v1/worker/jobs/:id/messages` (backend/src/controllers/worker.controller.ts:5780) returns the
  whole conversation on every poll. Wanted: `?after=<ISO createdAt>` returning only newer messages.
- Payment history: `GET /api/v1/payments/history` (backend/src/controllers/payment.controller.ts:930) loads every
  booking. Wanted: `?page=&limit=20` with `pagination {page,totalPages}`.

## Still open

- Booking tracking reads the booking twice per poll once an extra-work quote is approved
  (booking_repository.dart and extra_work_quotes_card.dart).
- Customer app start waits up to 8 s for Firebase and 3 s for the profile before the first screen
  (lib/main.dart:39-71).
- Login and OTP countdowns redraw their own small screen every second.
