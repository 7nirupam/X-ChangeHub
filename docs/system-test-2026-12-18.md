# XchangeHub system test report · 18 December 2026

**Decision — proceed to controlled device and staging tests.** The local tests found no failures in the final workload. They do not establish a safe production user count. No hosted data was modified, live mail sent, calls placed or payments made during these tests.

## Password recovery

The sign-in link had an empty callback. It now opens an editable email form prefilled from sign-in, validates and trims input, and calls the existing Firebase Auth reset service once per submission. An unknown address receives the same confirmation as a registered one. Connectivity and throttling failures give retry instructions. Users choose a new password through Firebase's emailed link. The reset flow grants no roles.

The widget tests exercise the real login button with a fake account and separately check validation, repeat taps, retry and success. Release acceptance still requires an owned test inbox. Request a link in a fresh build, open it, change the password, check that the old password fails and the new one works, then confirm that reusing the link fails. Verify the sender and link domain on Android. The previously built APK predates the fix.

## Measured local performance

Each row covers 4,000 operations with a fixed number of workers. Each worker waits for its previous response. Times in milliseconds include local queuing. The 95th percentile means 95% completed within the listed time.

| Workload | Workers | Errors | Ops/s | Median | p95 | p99 |
|---|---:|---:|---:|---:|---:|---:|
| Study SQL | 1 | 0 | 8,438 | 0.09 | 0.20 | 0.55 |
| Study SQL | 10 | 0 | 11,418 | 0.85 | 0.97 | 1.57 |
| Study SQL | 40 | 0 | 11,167 | 3.47 | 4.28 | 4.61 |
| Studio catalog | 1 | 0 | 3,106 | 0.27 | 0.44 | 1.94 |
| Studio catalog | 10 | 0 | 4,245 | 2.01 | 4.56 | 6.60 |
| Studio catalog | 40 | 0 | 4,669 | 7.76 | 10.72 | 17.36 |

Study SQL uses embedded PGlite with actual migrations except the clip expiry scheduler. It runs 80% challenge reads, 10% repeated correct answers and 10% admin case list reads on a tiny fixture. Retries awarded no additional points. PGlite serializes access. Throughput flattened above 10 workers while p95 increased more than fourfold. This measures local queueing and cannot size a hosted Postgres connection pool.

Studio runs on loopback using Node 22.23.5, in-memory SQLite, two demo identities and seeded workshop and mentor data. The first setup attempt returned 800 HTTP 401s for unsupported demo identities. The table includes only the corrected seeded run. Studio is a separate server path from the deployed Supabase functions. Both tests are short bursts on one Mac sharing resources with Flutter tests. No sustained traffic, realistic database size or network latency was simulated.

## Functional coverage and gaps

| Area | Result | Still open |
|---|---|---|
| Flutter | Default 19 passed, 6 skipped. Preview 25 passed. Suites overlap. | Physical Android startup, memory, frame timing and battery |
| Navigation | 25 cycles of four tab taps at each of 320, 800 and 1280 logical pixels, 300 taps total | Preview uses local data. No live marketplace or Firestore load |
| Supabase | 5 function tests passed for peer membership, anonymous requests, profiles and staff. Schema checks passed for isolation, quotas, permissions, moderation and challenge scoring | Hosted JWT checks, concurrent writes, RLS under production roles, scheduler and backups |
| RTC functions | 5 tests passed covering token scope, membership, renewal and allowances | Actual Agora audio/video, reconnects, device permissions, report evidence and consent on two devices |
| Studio | 18 tests passed including billing replay, entitlement isolation, mentor capacity, support and admin boundaries | Provider checkout, settlement, refunds and real support delivery |
| Static analysis | 200 informational findings, zero warnings or errors | Schedule Flutter deprecation cleanup |

## Release priorities

1. Test password recovery and a two-device exchange on the intended release build. Check that both parties can decline evidence capture and still report. Test notification delivery with the app closed. Existing exchange alerts are in-app only.
2. Verify suspension enforcement across older clients and direct Firestore access. The existing QA notes identify gaps. Check report expiry and deletion with synthetic evidence. Rotate the previously shared Agora certificate before launch.
3. Use an isolated staging project with synthetic accounts and realistic data. Ramp concurrent login, matching, exchange, learning, support and video renewal traffic. Record endpoint p95 and p99, rejected requests, database locks, provider quotas and cost. Include a sustained run and recovery after overload. Do not extrapolate live video capacity from token generation.
4. Restore build storage headroom. The first Flutter compilation exhausted disk space. Cleaning generated files and running sequentially allowed tests to finish. No new release was built.

## Reproduction

From the project root with dependencies installed, run the following commands. The load switch only starts the isolated SQL and Studio fixtures.

```sh
flutter test --no-pub -j 1
flutter test --no-pub -j 1 --dart-define=HUB_PREVIEW=true --dart-define=NAV_CYCLES=25
flutter analyze --no-pub
(cd studio && npm test)
(cd rtc-functions && npm test)
(cd supabase && deno test --node-modules-dir=none --allow-env tests)
XCH_LOAD=1 node supabase/tests/schema.cjs
```

[Recorded benchmark output](load-results-2026-12-18.txt)
