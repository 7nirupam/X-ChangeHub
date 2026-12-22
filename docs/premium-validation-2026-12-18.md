# XchangeHub premium validation · 18 December 2026

**Decision — ready for staging verification. Production capacity and end-to-end payment delivery remain unverified.** No deployment, production load or real charge was performed.

| Scope | Final result |
|---|---|
| Flutter default | 19 passed and 6 preview-only skips |
| Flutter preview | 25 passed, including 300 tab taps across 320, 800 and 1280 pixel layouts |
| Studio | 18 passed |
| RTC functions | 5 passed |
| Supabase Edge Functions | 6 passed |
| Local migrated database | Schema, permissions, bookings, billing, room access and moderation assertions passed |
| Flutter analyzer | 217 informational findings, zero warnings or errors |

The Flutter suites overlap. Low disk space interrupted the first run. Final runs loaded all test files in a single temporary entry point with one worker. The entry point was removed afterward. Three outdated expectations were corrected. Premium users reserve without opening checkout, free users must pay for priced sessions, and ticket replies appear on the conversation screen.

## Payment and access evidence

Razorpay accepted the test credentials on a read-only orders request (HTTP 200). No provider order or charge was created. Simulated API responses exercised order creation, signature verification, payment ownership, mismatched currency and amount, uncaptured and refunded payments, interrupted checkout recovery and webhook verification. A changed webhook body was rejected.

Local SQL checks covered duplicate booking, no Premium payment record, stale quotes, seat holds, capacity, time-limited room access for a scheduled session, duplicate capture, late-payment review, subscription replay, ticket privacy, stale responses, reporting and hiding a post. These checks used a single embedded database and do not prove concurrent transaction safety on hosted Postgres.

## Local load results

The database contained 10,000 additional synthetic profiles, tickets and discussions. The first page of each was read sequentially 100 times. Member list p95 was 2.36 ms, ticket list 2.64 ms and community feed 0.29 ms.

The separate burst benchmark used 4,000 operations per row. SQL mixed 80% challenge reads, 10% repeated answers and 10% staff case reads. Studio used a loopback HTTP server with SQLite, two demo identities and seeded catalog data. Both used the same Mac. Each worker waited for its response before submitting the next operation.

| Workload | Workers | Errors | Ops/s | p95 ms | p99 ms |
|---|---:|---:|---:|---:|---:|
| Study SQL | 1 | 0 | 11,085 | 0.13 | 0.20 |
| Study SQL | 10 | 0 | 12,965 | 0.80 | 1.28 |
| Study SQL | 40 | 0 | 13,024 | 3.55 | 4.30 |
| Studio catalog | 1 | 0 | 3,078 | 0.45 | 1.65 |
| Studio catalog | 10 | 0 | 4,034 | 4.72 | 6.83 |
| Studio catalog | 40 | 0 | 4,165 | 13.48 | 16.67 |

Throughput flattened as workers increased from 10 to 40. These short local measurements cannot predict hosted performance or concurrent video capacity. Reproduce with `XCH_LOAD=1 XCH_SCALE=1 node supabase/tests/schema.cjs` from the project root.

## Before launch

No Android device was attached. Verify a signed APK on two devices with Agora, real email reset delivery and mobile payment recovery. Use isolated Supabase staging for a Razorpay test transaction including actual webhook delivery. Test competing reservations for the last seat and subscription expiry during checkout. Measure sustained staging traffic with realistic account and session usage. Confirm refund handling and production payment configuration before enabling sales.

[Rollout and configuration](premium-rollout.md)
