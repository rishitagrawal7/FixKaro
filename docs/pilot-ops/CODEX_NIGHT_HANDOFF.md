# FixKaro pilot handoff

## Review and merge order

Main includes #139, #143 and #145 in that order. Skip #130 and #133.

## Worker follow-up

[Worker offers and payouts](https://github.com/rishitagrawal7/FixKaro/pulls?q=head%3Acodex-worker-2) covers signed-out actions, offer replacement, payout precision, mid-job recovery and battery guidance. Review the pushed head after fetching.

~~~powershell
"review codex-worker-2 at $(git rev-parse origin/codex-worker-2)"
~~~

W08 still needs a server deadline. W09, W22 and W23 still need pilot phone checks. Reopening a repository in a test cannot verify Android process death or push delivery.

## Previous PRs

PR | Branch | Reviewed or archived head | Verdict | Change
---|---|---|---|---
[#139](https://github.com/rishitagrawal7/FixKaro/pull/139) | codex-worker | f98172a29e0cb35fc0d27dcb50458a9c2081ef71 | MERGE-READY | Offline OTP/PIN block, status and cash confirmation, KYC, support, notices, deletion and payout journey
[#143](https://github.com/rishitagrawal7/FixKaro/pull/143) | codex-truecaller-fallback | 7f17dcc1baee13de48906b47b93d2e7c4d74d513 | MERGE-READY while disabled | Shared Worker and Customer fallback UI, fake SDK tests and provider plan
[#130](https://github.com/rishitagrawal7/FixKaro/pull/130) | flutter-worker-gaps | 22730156a5e1230d7ede27964db9b77a542de7e8 | Closed, superseded by #139 | Worker audit
[#133](https://github.com/rishitagrawal7/FixKaro/pull/133) | flutter-worker-p0 | b66f35124663f4060c03991065a4ae86f7fd3ae9 | Closed, superseded by #139 | Worker server confirmation

```text
review codex-worker at f98172a29e0cb35fc0d27dcb50458a9c2081ef71
review codex-truecaller-fallback at 7f17dcc1baee13de48906b47b93d2e7c4d74d513
```

Archived heads for comparison only

```text
review flutter-worker-gaps at 22730156a5e1230d7ede27964db9b77a542de7e8
review flutter-worker-p0 at b66f35124663f4060c03991065a4ae86f7fd3ae9
```

Both earlier code heads passed independent review, scope checks, Gitleaks and Flutter analysis with zero errors and warnings. Full Flutter tests passed separately (#139 1,598 and #143 1,536). CI NOT run (billing blocked). Combined branches have not been tested.

Customer support and tap-through work belongs to Agent 5 (#138 and #142). Admin alerts, money and operations belong to Agent 1 (#122 and #141). No duplicate app branches opened. Existing test/journeys_test.dart covers admin manual assignment and cash disputes. Customer web stays closed. Verify Admin at 1366×768 and tablet widths after integration. This review does not certify those branches.

## Admin web and tablet

[Admin layouts](https://github.com/rishitagrawal7/FixKaro/pulls?q=head%3Acodex-admin-web) can merge independently of [Worker #149](https://github.com/rishitagrawal7/FixKaro/pull/149). Review Worker first. Fetch before resolving the Admin head.

~~~text
review codex-worker-2 at 20b06410d8b2fd08b4d7dc915696034f7abaeee0
~~~

~~~powershell
"review codex-admin-web at $(git rev-parse origin/codex-admin-web)"
~~~

Worker #149 passed 1,614 tests. Check the Hindi in its PR. The Admin suite renders all 159 navigation entries at 1366×768, 768×1024 and 1024×768. It covers default and fake responses including unavailable data. Check live populated reports, permissions and dialogs in a browser with mouse and keyboard before pilot.

## BLOCKED

- Agent 2 should isolate worker-origin support tickets in backend/src/controllers/worker.controller.ts at 4291, 4313, 4350 and 4411. Return actual net ledger credit or period earnings for completion at 1703 and 1715. The gross bill cannot stand in for earnings.
- [[DECIDE]] Founder to define how to resolve cash discrepancies and failed proof uploads. Keep exact cash and proof requirements meanwhile.
- [[DECIDE]] Confirm a permission-free SMS grant with Truecaller or review phone permissions separately. No permissions added. Keep login_truecaller_fallback_enabled OFF. The shipped adapter returns unavailable and offers normal OTP. Agent 2 needs the state and proof endpoints in #143's TRUECALLER_FALLBACK_PLAN.md. Require provider validation and server-issued login before activation.

## Worker upgrade recovery

[Worker recovery PR](https://github.com/rishitagrawal7/FixKaro/pulls?q=head%3Acodex-worker-queue-recovery) includes #149. Review before upgrading a phone with an older queue. Check the offline start, completion and availability notices, OK, sign-out and same-worker login. Compare job state and ledger after reconnect. CI NOT run.

```powershell
"review codex-worker-queue-recovery at $(git rev-parse origin/codex-worker-queue-recovery)"
```

## Real phone checks

- Cheap Android at 360 dp and 1.3 text scale, both languages. Test OTP delivery, one-tap decline, normal OTP recovery and KYC camera uploads on a slow connection.
- Verify offer, cancellation and reschedule push while backgrounded and after process death. Try GPS denial, timeout and airplane mode at arrival, start, proof and cash collection. Reconnect and confirm no stale code replay.
- Complete a real cash job and reconcile the receipt, net credit and payout with office records. Test manual Truecaller SMS only after the blockers above are resolved.

## Native Hindi review for #139
- दस्तावेज़ की स्थिति नहीं देख सके।
- आप काम छोड़ेंगे तो FixKaro इसे किसी और पार्टनर को दे सकता है।
- जवाब लोड नहीं हुए।
- कोई जुड़ा काम नहीं
- इस चैट में काम की बात करें। फ़ोन नंबर और भुगतान की जानकारी साझा न करें।
- फ़ोटो भेजें
- यूपीआई आईडी
- खाता हटाने का अनुरोध बाकी है।
- खाता हटाने का पिछला अनुरोध रद्द हो गया।
- खाता हटाने के अनुरोध की स्थिति नहीं देख सके।
- खाता हटाने का अनुरोध रद्द नहीं हो सका।
- खाता हटाने का अनुरोध रद्द करें
- मिली नकद रकम (₹)
- दिखाई गई रकम डालें। अलग रकम मिली है तो FixKaro सपोर्ट से संपर्क करें।

## Native Hindi review for #143
- Truecaller से पुष्टि करें
- सामान्य OTP
- यहाँ Truecaller से पुष्टि नहीं हो सकती। लॉग इन करने के लिए सामान्य OTP चुनें।
- मोबाइल नंबर
- सही 10 अंकों का मोबाइल नंबर डालें।
- पहला नाम
- उपनाम (ज़रूरी नहीं)
- अपना पहला नाम डालें।
- कोड {seconds} सेकंड में खत्म होगा
- Truecaller कोड
- मिला हुआ कोड डालें।
- यह कोड गलत है। जांचकर फिर कोशिश करें।
- कोड खत्म हो गया। नया कोड मंगाएं।
- बहुत बार कोशिश हुई। सामान्य OTP चुनें या बाद में फिर कोशिश करें।
- लॉग इन की पुष्टि नहीं हुई। फिर कोशिश करें या सामान्य OTP चुनें।
- कोड भेजें
- नया कोड भेजें
- कोड की पुष्टि करें

## Follow-up review queue

Review #158 before upgrading older Worker devices. It includes #149. Admin web and shared polish are independent. CI NOT run. Each code PR records its local test count, exact head and reviewer verdict.

| PR | Branch | Scope |
| --- | --- | --- |
| [#158](https://github.com/rishitagrawal7/FixKaro/pull/158) | codex-worker-queue-recovery | Android Truecaller test variants and same-worker unsent notices. Includes #149. |
| [#149](https://github.com/rishitagrawal7/FixKaro/pull/149) | codex-worker-2 | Offer expiry, acknowledged actions, payout amounts, small screens and battery guide |
| [#153](https://github.com/rishitagrawal7/FixKaro/pull/153) | codex-admin-web | Console navigation, filters, tables, panels and 159 route checks |
| [Shared polish](https://github.com/rishitagrawal7/FixKaro/pulls?q=head%3Acodex-smooth) | codex-smooth | Customer notifications, Worker ratings, Admin audit and shared loading, empty and retry panels |

~~~text
review codex-worker-queue-recovery at a07ecb0d32a1f03850490d5d94afee322cbf8ed4
review codex-worker-2 at 20b06410d8b2fd08b4d7dc915696034f7abaeee0
review codex-admin-web at 9272ea7941beb87cc907c86f63d51167c1a61cf5
~~~

After fetching, paste this in PowerShell to print the review line for the commit that includes this handoff. The PR description also has the literal SHA.

~~~powershell
"review codex-smooth at $(git rev-parse origin/codex-smooth)"
~~~

Test populated audit records and short panels in a browser, and refresh notifications and ratings with limited connectivity on a device. Review #147 for ticket separation. For #158, verify the offline upgrade, OK and ledger refresh on a phone. Agent 1 should check 401 retries across accounts. Batch 12 expense and progress responses still need follow-up.

### Hindi for native review on #158
- नहीं भेजा गया: काम {ref} शुरू करने की जानकारी। काम खोलें और कोड फिर डालें।
- नहीं भेजा गया: काम {ref} पूरा करने की जानकारी। काम खोलें और कोड फिर डालें।
- आप काम के लिए उपलब्ध हैं या नहीं, फिर से चुनें।
- काम की स्थिति और कमाई की पुष्टि नहीं हुई है।
- ठीक है

### Hindi for native review on #149
- नए काम के लिए आप ऑफ़लाइन हैं। जाने से पहले मौजूदा काम की स्थिति देखें।
- बैटरी कम है तो फ़ोन चार्ज करें। ऐप बंद हो जाए तो उसे फिर खोलें और कोई कदम दोहराने से पहले काम की सूची रीफ़्रेश करें।
- समय खत्म हो गया। स्थिति देखने के लिए काम की सूची रीफ़्रेश करें।

### Hindi for native review on codex-smooth
- ऑडिट रिकॉर्ड लोड नहीं हुए।
- कोई ऑडिट रिकॉर्ड नहीं मिला
- इस खोज से कोई रिकॉर्ड नहीं मिला।
- अभी दिखाने के लिए कोई रिकॉर्ड नहीं है।
- कार्रवाई, व्यक्ति या रिकॉर्ड खोजें
- फिर से लोड करें
- कार्रवाई करने वाले की आईडी {actor}
- संबंधित रिकॉर्ड {target}
- ऑडिट की आईडी {id}

## Worker dues and tap-through

[Worker 3 PR](https://github.com/rishitagrawal7/FixKaro/pulls?q=head%3Acodex-worker-3) starts at 629382c with #158, #153 and #159 included. CI NOT run. The exact reviewed SHA is in the PR body. After fetching, copy the line printed by PowerShell.

~~~powershell
"review codex-worker-3 at $(git rev-parse origin/codex-worker-3)"
~~~

Check Home → FixKaro dues. Missing data stays unavailable. Agent 2 owns the dues and payment config fields. Review the Hindi lines in the PR before release. Performance work is on `claude-perf-data`.
