# Operating XchangeHub

## Local rehearsal

Use an unprivileged account with PostgreSQL binaries, Node with pg, Python 3 and Deno. Set PG_BIN and DENO_BIN if needed. From the repository root run the following.

```sh
node --test scripts/*.test.mjs
node supabase/tests/schema.cjs
SKIP_SQL_BENCH=1 SKIP_HTTP_BENCH=1 bash tools/staging/run.sh
```

Remove the two skip flags to include the isolated benchmarks. The harness creates temporary synthetic data, performs a cold restore and runs loopback checks. It excludes hosted scheduling extensions. Inspect the PASS lines and exit status. Do not point it at an existing cluster.

## Admin controls

Open Admin → Activity → Operations. Record the current policy before editing. Default free allowances are 1,000 per day and 5,000 per week. Premium has 1,000 per eight-hour session without rollover and 9,000 per week. Use a member reset only after checking the requester and reviewing usage. Confirm the audit entry and remaining balance. A reset does not replenish the platform budget.

Global daily token and estimated spend controls default to zero, which disables the corresponding ceiling. Set budgets before enabling broad access. Daily accounting uses India time. Estimated spending can overshoot with pending requests and differ from invoices. Reconcile with the provider. Pause AI during unexplained spikes, inspect reservations and settlements, then verify one controlled request before reopening.

Enable Firebase TOTP in staging first. Enroll staff and validate a separate emergency access path before enabling XCH_ADMIN_REQUIRE_TOTP=true. Enforcement defaults off. Verify that fresh sign-ins without a second factor cannot call staff endpoints. Do not depend on the mobile UI alone.

## Incident response

Acknowledge incidents, record the affected window and compare service errors with deployment times. Inspect webhook failures promptly and reconcile payments before replay. For call failures compare join latency and network summaries with a two-device call. Diagnostics are opt-in, so absence of reports cannot establish health. Resolve after confirming recovery and record the action taken.

The availability workflow checks expected rejection of unauthenticated requests. This cannot verify authenticated business flows. After publication configure XCH_TELEGRAM_TOKEN and XCH_TELEGRAM_CHAT in GitHub secrets for optional alerts. Confirm delivery with a staging exercise. No external delivery was tested locally.

## Staging and recovery

Use STAGE_SUPABASE_REF, STAGE_FIREBASE_PROJECT and STAGE_ACCESS_TOKEN in the staging environment. Verify the Firebase audience and project references. Save the previous commit, deployed rules and a restorable database snapshot before changes. Check migration compatibility with both app versions.

On failure stop promotion and pause affected features. The manual function rollback only restores function code. Check schema compatibility before using it. Restore rules separately if required. For data recovery restore to an isolated target first, compare row counts, identity mappings, privileges, payment ledgers and outstanding reservations, then reconcile intervening writes before cutover. Record recovery time and data loss. Never overwrite live data as a rehearsal.
