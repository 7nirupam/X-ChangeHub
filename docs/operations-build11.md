# XchangeHub mobile operations · Build 11

Open Admin panel → Activity → Operations. Select 15 minutes for incident triage or 24 hours for recent context. Refresh for a new snapshot. Times use the device clock zone. The database size and current database connection count are point-in-time readings, not capacity limits.

## Reading the dashboard

- The four mobile Edge Functions report eligible calls after identity, command or signature checks. Public rejections and preflight requests are excluded. Reading the Operations screen itself counts as Admin traffic after its response.
- Each function submits one aggregate update in the background per eligible request. This adds database work. No prompt, request body, account ID, email, token value or payment details are sent to the metrics table. Only bounded service names, status groups, counts, durations and reported token totals are retained.
- Each displayed interval includes the current partial minute. Data older than 24 hours is excluded and pruned on subsequent writes. No per-user usage or historical billing is available here.
- A 5xx response flags a service. 429 responses are counted separately from other 4xx responses. Average and peak times cover function execution up to response construction. Network latency and app rendering are excluded.
- AI generation includes attempts to create lessons, chat and review work. Token counts are provider-reported input and output, excluding missing usage. Do not use this as a wallet balance or invoice.
- Video access describes server requests. Audio quality, dropped calls, Flutter crashes, and device performance are not instrumented.
- Metrics are best effort. Worker termination or database outages can suppress reports. Missing rows do not establish uptime. No incident messages are sent.

## Triage

1. Run `node scripts/check-availability.mjs` from the repository root. This sends four sequential unauthenticated requests, never a purchase, model request or room join. It checks endpoint routing and the expected application rejection body. It cannot prove authenticated features work.
2. If a route fails, check the Supabase project and function logs. Compare the deployment timestamp with the first failure. Inspect database connections and project quotas before increasing traffic.
3. If the desk is empty, refresh after an admin action. Look for `ops_record failed` or `ops scheduling failed` in function logs. Missing metrics during an outage must be investigated independently.
4. For AI 502s check provider status, secret presence and wallet. For payment failures reconcile the provider transaction before attempting another payment. For video failures separate access grants from actual media transport.
5. Roll back affected function source to a known good release while retaining its existing Firebase or webhook verification. Old clients can operate without the telemetry table. Leave the additive migration in place until no writers use it.

## Release checks

The repository contains a Flutter and backend CI workflow and a half-hourly reachability workflow. The scheduled workflow requires publication on the GitHub default branch and Actions enabled. No production deployment job, external notifications or hosted staging target has been activated. Do not push the working directory wholesale. Review untracked application changes and exclude credentials, local signing material and Supabase temporary files.

Use isolated Postgres-compatible schema tests in supabase/tests, Deno tests in supabase, and Flutter tests with HUB_TEST_RELEASE and HUB_FIREBASE_RTC enabled. Capacity testing stays on staging.
