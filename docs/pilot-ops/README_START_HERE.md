# Start here (docs index)

Read this first, then only the files listed for your job. Status as of **2026-12-24**, main @ `aafcf7c`. Statuses come from headers, dates and cross-references; files were not all re-read in full. Nothing was moved or deleted.

## Current state
1. **Verdict: NO-GO** to invite real users (tracker v4: 13 fix-before-pilot rows; legal drafts still have `[[FILL]]`; founder server, keys, SMS and FCM steps open).
2. **Merged:** main includes PRs up to #81 (PR #33 is still open). Nothing since then.
3. **Open PRs:** code #80 (approval guard), #83 (appointment time and partner fixes), #84 (script follow-ups), #85 (money screens, after #80), #90 (daily check); docs #33, #82, #86, #87, #88, #89.
4. **Pushed, no open PR:** `backend-admin-s0`, `backend-contracts-1`, `backend-journey-1` (all backend). **Local only, not pushed:** `pilot-comms`.
5. **CI:** GitHub Actions blocked on billing until about 1 Jan; rely on local evidence. No phone test has been run.

## Read these for your job (in order, max 10)
Paths are under `docs/`. "Search" means look up your ID; do not read the whole file.

**A1: Flutter (`lib/`, `test/`)**
1. pilot-ops/LAUNCH_BLOCKERS_TRACKER.md
2. pilot-ops/FIX_PROMPTS.md
3. pilot-ops/LAUNCH_BLOCKERS_TRACKER.csv (search)
4. pilot-ops/API_CONTRACT_AUDIT.csv (search)
5. pilot-ops/PILOT_SCENARIO_TRACE.csv
6. pilot-ops/PILOT_POLICIES.md
7. pilot-ops/COPY_FIX_BATCHES.md (PR #88)
8. pilot-ops/APPROVAL_AMOUNT_CONTRACT.md (PR #80)
9. pilot-ops/FLUTTER_RELEASE_READINESS.md

**A2: Backend (`backend/`)**
1. pilot-ops/LAUNCH_BLOCKERS_TRACKER.md
2. pilot-ops/FIX_PROMPTS.md
3. pilot-ops/LAUNCH_BLOCKERS_TRACKER.csv (search)
4. pilot-ops/API_CONTRACT_AUDIT.csv (search)
5. pilot-ops/PILOT_SCENARIO_TRACE.csv
6. pilot-ops/PILOT_POLICIES.md
7. pilot-ops/ADMIN_ACCESS_P0_TRACE.md
8. pilot-ops/APPROVAL_AMOUNT_CONTRACT.md (PR #80)
9. ADMIN_RUNBOOK.md
10. ops/PRICE_CARD_AND_FAQ.md (a backend test reads it)

**A3: Server, build, scripts (`deploy/`, `scripts/`)**
1. pilot-ops/LAUNCH_BLOCKERS_TRACKER.md
2. pilot-ops/TODAY_FOUNDER_CHECKLIST.md
3. pilot-ops/LIGHTSAIL_FIRST_RUN_GUIDE.md
4. pilot-ops/SERVER_RUNBOOK_MIN.md
5. pilot-ops/ROLLBACK_AND_RESTORE.md
6. pilot-ops/BACKUPS_AND_KEYS.md
7. pilot-ops/APK_DISTRIBUTION.md
8. pilot-ops/FCM_SETUP_AND_T25.md
9. pilot-ops/LAUNCH_DAY_RUNBOOK.md
10. pilot-ops/PR64_FINAL_REVIEW.md

**Docs and review agent**
1. pilot-ops/README_START_HERE.md
2. pilot-ops/LAUNCH_BLOCKERS_TRACKER.md
3. pilot-ops/PILOT_POLICIES.md
4. pilot-ops/WAITING_ON_FOUNDER.md
5. pilot-ops/PILOT_KNOWN_ISSUES_WORKAROUNDS.md
6. pilot-ops/LEGAL_VS_PRODUCT.md (PR #89)
7. pilot-ops/REAL_PHONE_TEST_RUN_SHEET.md (PR #89)
8. pilot-ops/COPY_REVIEW_HI_EN.md (PR #87)
9. pilot-ops/REVIEW_*.md for the branch under review (PRs #82, #86)

**Business, comms and support writing**
1. pilot-ops/PILOT_POLICIES.md
2. pilot-ops/WAITING_ON_FOUNDER.md
3. pilot-ops/LEGAL_VS_PRODUCT.md (PR #89)
4. pilot-ops/SUPPORT_SOP.md
5. pilot-ops/PILOT_KNOWN_ISSUES_WORKAROUNDS.md
6. pilot-ops/CUSTOMER_FAQ_HI.md
7. pilot-ops/WORKER_TRAINING_HI.md
8. pilot-business/WORKER_PACK.md
9. pilot-ops/FIVE_MINUTE_CHECKS.md
10. ops/WHATSAPP_TEMPLATES_HI.md

## Do not use these numbers or claims
- **Tracker v1, v2, v3 counts are outdated** (v3 had 624 rows with many repeats). Only v4 counts: 333 open or partial; open P0/P1 151. v1-v3 exist only in git history, older branches and quotes in older docs.
- Counts inside any RECORD or SUPERSEDED file below (audits, reviews, `[[FILL]]` inventory) are as of their date.
- Do not copy money or time numbers from anywhere except `PILOT_POLICIES.md`.
- Public text: check `LEGAL_VS_PRODUCT.md` before repeating any police-check, refund, fee or privacy claim.

## Every file
CURRENT = use it. RECORD = true on its date; read only for background. SUPERSEDED = use the replacement. DRAFT = not approved. Owner: A1, A2, A3 as above.

### docs/pilot-ops
| File | Status | Purpose | Owner |
|---|---|---|---|
| ADMIN_ACCESS_P0_TRACE.md | RECORD | Why admin web sign-in and CORS fail on main (A-01) | A2 |
| API_CONTRACT_AUDIT.csv | CURRENT (for detail by ID) | App-vs-backend mismatches, file and line. 2,131 lines: search by ID, do not read whole | A1, A2 |
| API_CONTRACT_AUDIT.md | RECORD | Summary of the contract audit at `baa3180`; open/closed state is in the tracker | A1, A2 |
| APK_DISTRIBUTION.md | CURRENT | How pilot users get and verify the APKs | A3, Founder |
| AWS_SETUP_MINIMAL.md | CURRENT | One-time IAM setup for the cloud scripts | A3, Founder |
| BACKUPS_AND_KEYS.md | CURRENT | What is backed up, where, how long | A3 |
| CI_COST_REDUCTION_PROPOSAL.md | DRAFT | CI change to apply on or after 1 Jan; not active | A3 |
| CUSTOMER_FAQ_HI.md | DRAFT | Hindi customer answers; numbers need founder confirmation | Comms |
| DAY1_FOUNDER_SHEET.md | CURRENT | Printable daily sheet, including the cash table | Founder |
| DEPLOYMENT_REVIEW.md | SUPERSEDED by DEPLOY_REVIEW_2 + tracker | First deploy review | A3 |
| DEPLOY_REVIEW_2.md | RECORD | Second deploy review; findings use old `D-` ids (now `DR-D-`) | A3 |
| DEPLOY_REVIEW_2_FINDINGS.csv | SUPERSEDED by the tracker CSV | Rows of the second deploy review | A3 |
| DEVICE_TEST_PLAYBOOK.md | CURRENT (exact screen text); run order superseded by REAL_PHONE_TEST_RUN_SHEET (PR #89) | Steps and button names for T01-T38 | Founder |
| FCM_SETUP_AND_T25.md | CURRENT | Push setup and the job-alert test | A3, Founder |
| FIVE_MINUTE_CHECKS.md | CURRENT | Unverified public-launch claims the founder can check fast | Founder |
| FIX_PROMPTS.md | CURRENT (v4 section); older sections may already be queued or done | Ready-to-paste fix prompts | A1, A2 |
| FLUTTER_RELEASE_READINESS.md | RECORD | What the release-readiness branch did and did not do | A1 |
| FLUTTER_UX_AUDIT.md | SUPERSEDED by the tracker CSV | First UX audit (18 Dec) | A1 |
| FLUTTER_UX_AUDIT_2.md | SUPERSEDED by the tracker CSV | UX audit, part 2 | A1 |
| FOUNDER_CRITICAL_PATH.md | SUPERSEDED by TODAY_FOUNDER_CHECKLIST and FOUNDER_NEXT_72H | 18 Dec founder path | Founder |
| FOUNDER_NEXT_72H.md | CURRENT | The next founder actions, in order | Founder |
| FOUNDER_STEP_BY_STEP.md | SUPERSEDED by TODAY_FOUNDER_CHECKLIST and LIGHTSAIL_FIRST_RUN_GUIDE | 18 Dec step guide | Founder |
| LAUNCH_AUTOMATION_REVIEW.md | RECORD | Review of the release and server scripts (LA ids) | A3 |
| LAUNCH_AUTOMATION_REVIEW_FINDINGS.csv | SUPERSEDED by the tracker CSV | LA rows | A3 |
| LAUNCH_BLOCKERS_TRACKER.csv | CURRENT (v4). 425 lines: filter by ID or owner | The one list of open issues | All |
| LAUNCH_BLOCKERS_TRACKER.md | CURRENT (v4, checked at `ae398c6`) | Verdict, fix-before-pilot rows, workarounds | All |
| LAUNCH_DAY_RUNBOOK.md | CURRENT | Launch day and first 72 hours | Founder, A3 |
| LAUNCH_DAY_RUNBOOK_GAPS.md | SUPERSEDED by the later runbook edits (not re-checked line by line) | Gaps found in the first runbook | A3 |
| LIGHTSAIL_FIRST_RUN_GUIDE.md | CURRENT | Server first run: commands and failures | A3, Founder |
| OPEN_PR_REVIEWS.csv | SUPERSEDED by OPEN_PR_REVIEWS_3 and PR64_FINAL_REVIEW | PR review rows, round 1 | Docs |
| OPEN_PR_REVIEWS.md | SUPERSEDED by OPEN_PR_REVIEWS_3 and PR64_FINAL_REVIEW | PR reviews, round 1 | Docs |
| OPEN_PR_REVIEWS_3.csv | RECORD (those PRs are merged) | PR review rows, round 3 | Docs |
| OPEN_PR_REVIEWS_3.md | RECORD (those PRs are merged) | PR reviews, round 3 | Docs |
| PILOT_CALENDAR.md | CURRENT (launch date `[[FILL]]`) | Day 0 to day 14 tasks | Founder |
| PILOT_JOURNEY_AUDIT.md | RECORD; open/closed state is in the tracker | Source of the PJ ids and policy calls | A1, A2 |
| PILOT_JOURNEY_FINDINGS.csv | SUPERSEDED by the tracker CSV | PJ rows | A1, A2 |
| PILOT_KNOWN_ISSUES_WORKAROUNDS.md | CURRENT | Manual step for each open problem (W ids) | Founder, Support |
| PILOT_POLICIES.md | CURRENT, but every number awaits founder approval | The only source of money and time rules | All |
| PILOT_SCENARIO_TRACE.csv | CURRENT (C-T, B-T, A-T ids) | 10 scenarios, row per problem | A1, A2 |
| PILOT_SCENARIO_TRACE.md | RECORD | 10 scenarios traced at `ae398c6` | A1, A2 |
| PILOT_WEEK1_OPS.md | CURRENT | Week-1 operations and kill switches | Founder |
| PR64_FINAL_REVIEW.md | RECORD (follow-ups in PR #84) | Final review of PR #64 | A3 |
| PRIVACY_DATAFLOW_AUDIT.csv | RECORD; some rows fixed since | Code vs privacy text (PV ids) | A1, A2 |
| PRIVACY_DATAFLOW_AUDIT.md | RECORD; some rows fixed since | Same, explained | A1, A2 |
| PUBLIC_LAUNCH_FACTCHECK.csv | CURRENT | Source status of public-launch claims | Docs |
| PUBLIC_LAUNCH_FACTCHECK.md | RECORD (checked PR #57, now replaced) | Fact-check summary | Docs |
| REAL_PHONE_TEST_PLAN.md | SUPERSEDED by REAL_PHONE_TEST_RUN_SHEET once PR #89 merges | Detailed T01-T37 with code references | Founder |
| ROLLBACK_AND_RESTORE.md | CURRENT | Image rollback vs database restore | A3 |
| SECURITY_REVIEW.md | SUPERSEDED by SECURITY_REVIEW_P2 + tracker (many fixed) | Pre-pilot security review (SR ids) | A2 |
| SECURITY_REVIEW_FINDINGS.csv | SUPERSEDED by the tracker CSV | SR rows | A2 |
| SECURITY_REVIEW_P2.md | RECORD | Second pass on P2 security findings | A2 |
| SECURITY_REVIEW_P2_FINDINGS.csv | SUPERSEDED by the tracker CSV | Its rows | A2 |
| SERVER_RUNBOOK_MIN.md | CURRENT | One-page server commands | A3 |
| STOP_THRESHOLDS.md | CURRENT | When to stop bookings | Founder |
| SUPPORT_SOP.md | CURRENT | Support and escalation | Support |
| TRUECALLER_SETUP_CHECK.md (in PR from `truecaller-check`) | CURRENT once merged | Truecaller key names, routes, what is untested, steps | A1, A3, Founder |
| TEST_GAP_AUDIT.csv | RECORD; Agent 1 items TG-22..30 since done | Missing tests (TG ids) | A1, A2 |
| TEST_GAP_AUDIT.md | RECORD; SOS "D1" text is outdated (apps no longer send SOS) | Where a bug could ship with green tests | A1, A2 |
| TODAY_FOUNDER_CHECKLIST.md | CURRENT | Founder-only staging and build steps | Founder |
| WAITING_ON_FOUNDER.md | CURRENT | Open decisions with defaults | Founder |
| WORKER_ONBOARDING_CHECKLIST.md | CURRENT | Onboarding and ID checks | Founder, Ops |
| WORKER_TRAINING_HI.md | DRAFT | Hindi partner training; numbers need confirmation | Comms |
| ci.yml.proposed | DRAFT | Proposed CI file; not active | A3 |
| README_START_HERE.md | CURRENT | This index | Docs |

### docs/pilot-business
| File | Status | Purpose | Owner |
|---|---|---|---|
| FILL_INVENTORY.md | RECORD (23 Dec; counts may have moved) | Every `[[FILL]]` placeholder | Business |
| RATE_CARD_GWALIOR.md | DRAFT | Market benchmarks, not FixKaro prices | Business |
| WORKER_PACK.md | DRAFT | Partner recruitment and rules pack, Hindi/Hinglish | Business |

### docs/pilot-trackers
| File | Status | Purpose | Owner |
|---|---|---|---|
| BOOKINGS_DAILY_LOG.csv | CURRENT (blank template) | Daily booking numbers | Founder |
| CUSTOMER_LIST.csv | CURRENT (template, fake rows) | Invited customers; never commit a filled copy | Founder |
| DAILY_CASH_RECON.csv | CURRENT (template) | Cash reconciliation | Founder |
| DAY1_STOP_TRIGGERS.csv | CURRENT (thresholds as of 24 Dec) | Day-1 stop checklist | Founder |
| FEEDBACK_LOG.csv | CURRENT (template) | Feedback | Founder |
| ISSUES_LOG.csv | CURRENT (template) | Issues | Founder |
| README.md | CURRENT | How to use these sheets | Founder |
| WORKER_PIPELINE.csv | CURRENT (template) | Partner pipeline | Founder |

### docs/public-launch
| File | Status | Purpose | Owner |
|---|---|---|---|
| LEGAL_COMPLIANCE_CHECKLIST.md | DRAFT | Questions for CA and lawyer | Business |
| LOGIN_FALLBACK_OPTIONS.md | DRAFT | Login without Truecaller, SMS options | Business |
| PAYMENTS_READINESS.md | DRAFT | What online payments need | Business |
| PILOT_DATA_TO_COLLECT.md | DRAFT | Evidence for public go / no-go | Business |
| PLAY_PRODUCTION_PLAN.md | DRAFT | Play Store plan | Business |
| PUBLIC_LAUNCH_ROADMAP.md | DRAFT | Roadmap to 31 Mar 2027 (targets) | Business |
| SUPPLY_AND_OPS_PLAN.md | DRAFT | Worker supply and staffing plan | Business |
| UNIT_ECONOMICS.md | DRAFT | Assumptions; volumes unfilled | Business |
| UNIT_ECONOMICS_TEMPLATE.csv | DRAFT (blank; example values are fake) | Sheet for unit economics | Business |

### docs/legal
| File | Status | Purpose | Owner |
|---|---|---|---|
| DATA_DELETION.md | DRAFT: DO NOT PUBLISH | Account deletion page | Business, lawyer |
| OPEN_QUESTIONS.md | DRAFT | Facts code could not settle | Business |
| PRIVACY_POLICY.md | DRAFT: DO NOT PUBLISH | Privacy policy (EN + Hindi) | Business, lawyer |
| TERMS.md | DRAFT: DO NOT PUBLISH | Terms of service | Business, lawyer |
| TRUECALLER_CONSENT_TEXT.md | DRAFT | Consent wording for Truecaller | Business, lawyer |

### docs/pilot-comms (local branch `pilot-comms` only; not on main, not pushed)
| File | Status | Purpose | Owner |
|---|---|---|---|
| CUSTOMER_FEEDBACK_SCRIPTS.md | DRAFT | Feedback call scripts | Comms |
| POSTER_AND_STATUS_TEXT.md | DRAFT | Poster and WhatsApp status text | Comms |
| REVIEW_NOTES.md | DRAFT | Notes on the comms kit | Comms |
| WHATSAPP_TEMPLATES.md | DRAFT | Customer WhatsApp templates | Comms |
| WORKER_FIRST_WEEK_MESSAGES.md | DRAFT | Partner messages for week 1 | Comms |

### In open PRs (not on main yet)
| File | PR | Status | Purpose | Owner |
|---|---|---|---|---|
| APPROVAL_AMOUNT_CONTRACT.md | #80, #85 | CURRENT once merged | Approval amount rules, app and backend | A1, A2 |
| LAUNCH_DAY_RUNBOOK.md (old copy) | #33 | DO NOT USE: main has a newer file | Old runbook | A3 |
| REVIEW_flutter-tests-1.md, REVIEW_backend-journey-1_partial.md | #82 | RECORD | Branch reviews | Docs |
| REVIEW_backend-journey-1_rest.md, REVIEW_scripts-tests-1.md | #86 | RECORD | Branch reviews | Docs |
| COPY_REVIEW_HI_EN.md / .csv | #87 | RECORD | 364 copy findings | A1 |
| COPY_FIX_BATCHES.md | #88 | CURRENT | P0 copy text to paste (overrides the review) | A1 |
| REAL_PHONE_TEST_RUN_SHEET.md | #89 | CURRENT | The test run order | Founder |
| LEGAL_VS_PRODUCT.md | #89 | CURRENT | Legal claims vs code | Docs, lawyer |

The old `public-launch-docs-2` branch (PR #57 set) is replaced by `docs/public-launch/` on main: do not use it.
