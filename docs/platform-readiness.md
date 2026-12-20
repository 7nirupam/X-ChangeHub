# XchangeHub platform readiness · 19 December 2026

**Local validation only. Hold production rollout.** No APK, cloud changes or hosted traffic in this iteration.

## What the benchmark measures

The loopback workload alternated support thread and community reads against PostgreSQL 17 with 10,000 synthetic profiles. Each measured step ran for ten seconds. Firebase claims and the database gateway were simulated locally. This excludes internet latency, hosted connection limits, TLS, mobile rendering, real authentication, payments, AI inference and Agora media.

| At 200 concurrent HTTP clients | Requests/s | p95 ms | p99 ms |
|---|---:|---:|---:|
| Metrics off | 16,337 | 14.10 | 15.33 |
| One metrics write per request | 8,336 | 30.72 | 35.28 |
| Batched metrics | 16,312 | 13.66 | 15.95 |

Batching groups counts by worker, service and status for up to 25 ms or 100 requests. Across the batched run including warmups, all 786,682 requests reconciled with stored counts and none failed. Abrupt worker termination can still lose pending metrics. Keep financial and quota records transactional. The [measurements](platform-benchmark.csv) are single runs. SQL rows measure database operations per second. These results cannot establish a production user ceiling.

## Verification

- Deno type checks and 13 tests, six database check groups and five Node automation tests passed.
- Firestore emulator checks passed for signup, profile isolation, exchanges, replay prevention and marketplace completion.
- A stopped local database was copied, restored and restarted. Profile count, identity links and control permissions survived. This does not validate hosted backups or scheduled cleanup.
- With a shared test limit of 1,000 tokens, 3 of 24 simultaneous accounts obtained reservations. The other 21 were refused. The same-account lease and refunds passed.
- Local HTTP checks covered staff access, simulated MFA, pausing AI, mock completions, quota reset, call reporting and dashboard retrieval.
- Flutter analysis returned 253 informational findings including deprecations. Gradle help succeeded. Native SDK behavior still needs device testing.

## Before promotion

1. Follow the [operations runbook](platform-runbook.md). Use separate staging Firebase and Supabase projects. Run the staging workflow in check mode and verify target IDs before applying migrations. Confirm that staging credentials cannot deploy production.
2. Inventory legacy usernames, resolve case collisions and backfill lowercase reservations. Coordinate Firestore rules with client version enforcement. Older signup queries run before authentication and older reward writes may fail. Test both upgrade and fresh install. Review signed-in access to legacy user documents containing email and exchange documents before wider release.
3. Test real Firebase sign-in, password reset links, verified staff access, MFA enrollment and recovery, unauthorized access, both membership tiers, payment retries and webhook reconciliation in isolated test mode. Verify AI token settlement with real provider responses. Rotate previously shared credentials in a coordinated maintenance window.
4. Use two physical devices for Agora joins, permission denial, reconnects, reporting, diagnostics consent and push delivery. Verify Android and iOS crash and performance events with diagnostics on and off.
5. Exercise hosted backup recovery and alert delivery. Run staging-only ramps with realistic writes, authenticated sessions and provider budgets. Track errors, latency, pool saturation and costs. Stop on sustained degradation. Establish capacity from repeated stable runs and a soak test before making a user-count commitment.
