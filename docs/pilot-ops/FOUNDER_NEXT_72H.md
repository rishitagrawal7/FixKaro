# Founder plan v2: 25-31 Dec 2026

Likha: 2026-12-25, `main` = `97f0745`. Code aur docs padhkar likha hai; **server, phone ya CI par kuch run nahi hua**. Dates target hain, vaada nahi. Keys, password, token kabhi chat, git ya screenshot mein nahi. (File ka naam purana hai; plan ab 7 din ka hai.)

**Sabse bada risk:** `--mode pilot` (asli users) ko MSG91 + DLT chahiye. Approval kab aayegi: **UNVERIFIED**. Aaj hi apply karo. Bina iske sirf testers chalenge.

**Update (25 Dec, baad mein):** `main` = `ec4fa40`, **#120 merge ho chuka**, uske findings khule hain (`REVIEW_BATCH_10.md`, branch `review-10`):
- **HOLD web deploy:** web par "I paid in cash" ke baad bhi "Pay online" chalu rehta hai (do baar payment). `main` aur #122 dono mein.
- **HOLD release APK:** `main` par photos mein GPS reh sakta hai. #122 app side par hataata hai (mera review nahi hua); server par hatana phir bhi baaki (U-04).

## 0. Gates aaj (`main` 97f0745, code se dobara padha)

**22 mein se: 15 CLOSED, 6 PARTIAL, 1 OPEN.** (24 Dec ko `GATES_ON_MAIN.md`, PR #104: 5 / 5 / 12.)

| Gate | State | Abhi kya | Pilot block? |
|---|---|---|---|
| 7 Unclaimed-booking alert | **OPEN** | PR #113 (screen #107 se merged hai) | Nahi: Bookings khud dekho |
| 10 Account deletion | PARTIAL | Purana bug band; web deletion page nahi; kuch files reh jaati hain (audit U-03) | Public launch se pehle |
| 11 18+ / consent wapas | PARTIAL | Is baar dobara nahi padha | Nahi |
| 13 Job alert (FCM) | PARTIAL | Keys aapko deni hain | Nahi: partner ko phone karo |
| 19 Price change audit | PARTIAL | Apply theek; kuch audit rows gum (e.g. **Mark Paid** wala, `bookings-command-center.controller.ts:1562`) | Nahi: price mat badlo, Mark Paid mat dabao |
| 20 Paid bill kam karna | PARTIAL | Is baar dobara nahi padha | Nahi: kabhi kam mat karo |
| 21 Monitoring | PARTIAL | Server par install baaki | Nahi, par 29 Dec ko lagao |

CLOSED: 1-6, 8, 9, 12, 14-18, 22 (numbers `LAUNCH_GATES.md` wale, PR #118). Note:
- Gate 17 (Copy): #106 se daave hat gaye. Ek "5% GST" string `strings_common.dart:315` mein bachi hai; mujhe koi screen use karti nahi mili. Phone par padho.
- Gate 5 sirf Money Hub refund ka hai; price change par founder limit nahi.

## 1. Merge order

#106 aur #109-#112 merge ho chuke. **#113 merge hone tak koi deploy nahi.**

| # | Kya | Hold / shart | Kaun |
|---|---|---|---|
| 1 | **#113** fix-v3 | GitHub par conflict: `scripts/tests/mutants.json`. `main` ko branch mein merge (dono sides), full suite, QA, phir aap merge. Code review MERGE-OK `e5ab8db` par (`REVIEW_BATCH_8.md`, branch `review-8`) | Agent 2, phir aap |
| 2 | **#118** go_nogo gates | Independent review baaki; CI nahi chala. #113 ke baad `main` merge karna pad sakta hai (`mutants.json`) | Review agent, Agent 3 |
| 3 | **#122** flutter fixes 5 (**#120 already merged**) | **HOLD** jab tak web double-pay aur GPS findings fix na hon; phir naye head par review. #122 mein GPS ka app-side fix hai, web double-pay ka nahi | Agent 1, review agent |
| 4 | #89 (run sheet), #93 (Truecaller check) | Docs; neeche ka plan inhe use karta hai, pehle merge | Aap |
| 5 | #82, #86, #87, #88, #99, #100, #103, #104, #105, phir #92 (docs index, sabse last) | Docs; local check mein conflict nahi. #104 ke gate numbers purane hain | Aap |
| - | #33 | **Close karo**: conflict hai, runbook `main` par pehle se hai | Aap |
| - | #98 gradle | **Merge mat karo**: build verify nahi hua | Agent 1 |
| - | #116 CI cost | **Billing theek hone tak ruko** | Aap, Agent 3 |

#106 ke review ke baad wale fix commits (`4986b27` tak) ka alag review nahi hua: tests 11, 12 aur "Retry Payout" button khud dekho.

## 2. Din-wise plan

"Review agent" = docs/read-only session. Agent 1 = Flutter, Agent 2 = backend, Agent 3 = server/scripts.

### 25 Dec: faisle, accounts, merge

| Aap | Agent | Done matlab |
|---|---|---|
| `FOUNDER_DECISIONS_ONE_SHEET.md`: D1-D6, D9, D10 ka jawab | - | Jawab likhe hue |
| MSG91 + DLT registration shuru (D2) | - | Application submit |
| Keystore: `scripts\release\make_keystore.ps1`, 2 offline backups (`FOUNDER_STEP_BY_STEP.md` section 1) | - | 2 jagah copy; SHA-1 note |
| `DATA_ENCRYPTION_KEY`, 2 backups (section 5) | - | 2 jagah copy |
| AWS account, domain, budget alert (`scripts\cloud\budget_alert.ps1`). Cost ~$13-16/month (section 6, 18 Dec ka check) | - | Login ho gaya, domain aapke paas |
| #113 green hone par merge | Agent 2: #113 conflict. Review agent: #118, #122. Agent 1: web double-pay fix | #113 merged |

### 26 Dec: server

| Aap | Agent | Done matlab |
|---|---|---|
| Dry run: `scripts\cloud\lightsail_create.ps1 -SshCidr <ip>/32 -Domain <domain>`; output padho; phir wahi command `-Apply` ke saath (paisa lagta hai) | Agent 3: output check | Server + static IP; SSH sirf aapke IP par |
| DNS: `staging`, `staging-admin`, `staging-api` (`docs/STAGING_RUNBOOK.md`) | - | Teeno naam IP par |
| Server par: `bash bootstrap_server.sh --domain <d> --email <e> --mode pilot --payment cash` (MSG91 ready nahi to `--mode staging`) | Agent 3: error fix | `https://staging-api.<d>/ready` ready; `scripts\staging\smoke.ps1 -Domain <d>` exit 0 |
| First admin: `docker compose --env-file staging.env exec -it backend npm run admin:first` (`STAGING_RUNBOOK.md` step 10) | - | Admin web login + 6-digit code; recovery codes offline |
| `./restore-test.sh` | - | Pass; date note karo |

Server par `seed_gwalior_pilot.ts` **mat** chalao (woh mana karta hai). Admin phone kho jaye: `npm run admin:reset-2fa -- <phone>`.

### 27 Dec: keys, data, APK

| Aap | Agent | Done matlab |
|---|---|---|
| Firebase worker app + `google-services.json` (section 3); `FIREBASE_PROJECT_ID`, `FIREBASE_CLIENT_EMAIL`, `FIREBASE_PRIVATE_KEY`, `FIREBASE_STORAGE_BUCKET` `staging.env` mein (bucket uploads ke liye; #118 merge hone ke baad iske bina pilot preflight FAIL); backend restart | Agent 3: `server_env_check.sh` | Check pass |
| Truecaller release credential: `in.fixkaro.customer`, `in.fixkaro.worker` + release SHA-1 (section 4, `TRUECALLER_SETUP_CHECK.md`). Flag **OFF** rakho | - | Submit ho gaya; client IDs `android/local.properties` aur `staging.env` mein |
| Admin panel: pincodes, services, prices (D5), GST (D6), online + YouPI OFF (D9) | - | Test address par price sahi |
| GPS wala HOLD hatne ke baad APK: `scripts\release\build_all.ps1 -ApiBaseUrl https://staging-api.<d>` (nayi keystore ho to `-ExpectedSha1 <SHA-1>` do) | Agent 1: build error fix | Customer + worker signed APK, SHA-1 match |

`TRUECALLER_SETUP_CHECK.md` ka "PR #83 merge karo" step **ho chuka** (partner app ab flags load karta hai).

### 28 Dec: 12 must-pass phone tests

`REAL_PHONE_TEST_RUN_SHEET.md` section A (2 phones + admin, ~85 min): T24, T38, **T25 (push: partner phone lock karke)**, T03, T04, T11, T12, N02, T23 (online ON ho tabhi), T14, N05, T37.

- Aap: test chalao, P/F/B likho. Fail par owner agent fix kare; review agent fix dekhe.
- Sheet kuch jagah purani hai: cancel-after-arrival (T26) ab **mana hona chahiye**; N01, N06, N08 ke fix merged hain; N03 ko #113 chahiye.
- T37 tab tak fail hoga jab tak `docs/legal` mein `[[FILL]]` hai (D3, D4).
- **Done:** 12/12 pass (online OFF ho to T23 = N/A).

### 29 Dec: fix, monitoring, go_nogo

| Aap | Agent | Done matlab |
|---|---|---|
| Fix wala server update approve karo (`deploy/staging/deploy_update.sh`), nayi APK | Agent 1/2/3 fix; fail tests dobara | Sab STOP tests pass |
| Alert keys do; `deploy/staging/monitoring/install_monitoring.sh`; `HEARTBEAT_URL` set (`OBSERVABILITY.md`) | Agent 3: docker timeout fix (`REVIEW_BATCH_9.md`, #102 item 1) | `monitor.sh --self-test` ka message phone par |
| `scripts\release\go_nogo.ps1 -ApiBaseUrl https://staging-api.<d> -AdminUrl https://staging-admin.<d> -ServerEnvChecked -ServerSshKey <key> -ServerRestoreTested <date> -AskAdminToken` | - | NO-GO ki har line ka owner |

`-AskAdminToken` aur gate checks **#118 merge hone ke baad** hi milte hain. Token sirf us hidden prompt mein.

**Rule:** live host par `-AskAdminToken` **tab tak mat lagao** jab tak preflight aur smoke PASS na hon. Pehle bina is switch ke chalao (nateeja NO-GO hi aayega, admin checks NOT CHECKED), preflight + smoke PASS dekho, URL dobara padho, tab switch ke saath chalao.

### 30 Dec: decision + training

- Aap: section 3 bharo, GO / NO-GO likho. 5-10 partner aur customer se time lo.
- Partners: APK install, OTP login, ek dummy job (`LAUNCH_DAY_RUNBOOK.md`).
- Agents: sirf STOP bugs; naya feature nahi.

### 31 Dec: soft launch (sirf GO ho to)

Section 5. NO-GO ho to sirf bache hue tests; date aage badhao.

## 3. GO / NO-GO

**GO tabhi jab sab haan:**

- [ ] Gates 1, 2, 8, 9, 17 phone/server par sahi chale; gate 10 ka delete test pass
- [ ] #113 merged aur deployed
- [ ] Web double-pay fixed; photos se GPS hatta hai (`REVIEW_BATCH_10.md`)
- [ ] 12 must-pass 12/12
- [ ] `go_nogo.ps1` GO, aur uski MANUAL list aapne tick ki (script ka GO unhe cover nahi karta)
- [ ] `restore-test.sh` pass; keys/keystore ke 2 backups
- [ ] Asli phone par MSG91 ka OTP aaya
- [ ] Faisle D1-D6, D9, D10, D13; legal pages publish (D4); support number asli

**Aapke extra faisle:**

| Faisla | Meri recommendation |
|---|---|
| Upload security (`SUPPLY_CHAIN_AUDIT.md` U-01 se U-04, P1) | U-01, U-02 asli KYC upload se pehle fix; tab tak STAFF account mat banao |
| Reopen/refund aur bina UTR payout "paid" (audit M1, M2; PR #105) | Pilot mein sirf founder admin; payout batches nahi |
| Online payment | OFF (cash pilot) |

**Ek bhi STOP fail = NO-GO.** Launch ke baad pause rules: `STOP_THRESHOLDS.md` (jo number pehle lage).

## 4. Agar gadbad ho

| Problem | Kya karo |
|---|---|
| Truecaller approval late | Kuch mat roko: flag OFF, OTP chalta hai; T01/T02 baad mein. Approval time **UNVERIFIED** |
| MSG91/DLT late | Asli users invite mat karo. `--mode staging` mein testers se practice. Fixed OTP ya demo login **kabhi nahi** |
| Server / deploy fail | `SERVER_RUNBOOK_MIN.md`; update ke baad bigde to `deploy/staging/rollback.sh`. Data restore se pehle backup `restore-test.sh` se jaancho. Theek na ho to new bookings OFF (`scripts\ops\kill_switch.ps1`) |
| Koi T-test fail | STOP wala: launch ruke, bug report (`DEVICE_TEST_PLAYBOOK.md` section 4), owner agent fix, wahi test dobara. STOP nahi: workaround `PILOT_KNOWN_ISSUES_WORKAROUNDS.md` mein |
| 1 Jan ko bhi Actions billing blocked | #116 ruka rahe. Har PR par `scripts\ci\local_evidence.ps1` + secret scan + QA, head SHA ke saath; `main` par seedha push nahi. Pilot iske bina chal sakta hai |
| Monitoring alert nahi aata | Har 30 min admin Dashboard aur Bookings khud dekho |

## 5. Day-1 subah (pehle 5-10 partner/customer)

**Kholne se pehle**
- [ ] `/ready` ready; `smoke.ps1` exit 0; raat ka backup bana
- [ ] `monitor.sh --status` saaf
- [ ] Admin login chalta hai; Dashboard alerts mein "Not checked" nahi
- [ ] Online payment + YouPI OFF; new bookings ON; pincodes/prices sahi
- [ ] Support phone charged aur aapke paas; kill switch command ready

**Partners**
- [ ] Har ek ki ID aapne dekhi (D10); sahi APK, OTP login, online, location + notification ON, battery saver OFF
- [ ] Ek dummy job ka alert pahuncha

**Customers**
- [ ] Sirf jaan-pehchaan wale, pincode andar; "cash payment" pehle batao; time/refund ki koi guarantee mat do

**Din bhar**
- [ ] Har booking: partner ko phone, status dekho, cash kagaz + app dono mein
- [ ] Har 30 min Dashboard (SOS sabse pehle)
- [ ] **Mark Paid** nahi, price change nahi, paid bill kam nahi
- [ ] Shaam: bookings, cancel, shikayat, cash mila? `STOP_THRESHOLDS.md` se match
