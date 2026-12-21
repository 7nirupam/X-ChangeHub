# Android build 9 · AI allowance

The mobile learning function resolves Firebase identity and suspension status. The database determines membership, never the client. Free accounts can chat. Premium accounts also have course generation and reviews. Checking quiz answers uses no inference.

| Plan | Short window | Seven-day window |
| --- | --- | --- |
| Free | 1,000 generated tokens until midnight in India | 5,000 |
| Premium | 1,000 generated tokens over eight hours | 9,000 |

The first accepted generation starts each applicable window. After expiry the next request starts a new window. Resets are independent and never add unused tokens. Changing plan resets the short window and preserves weekly spend. The app displays reset times in the device time zone. Refresh an open screen to load fresh balances.

The database locks a per-user row, reserves at most the smaller remaining balance and issues a single 55-second lease. Chat is capped at 400 tokens, reviews at 350 and lessons at 1,000. Settlement refunds unused tokens based on JarvisLabs completion_tokens. Missing usage on a successful response costs the reservation. A request rejected by the provider before generation refunds the reservation. An abandoned lease expires with its reservation charged. A truncated or invalid generated response can still spend tokens. Prompt and history tokens affect provider billing separately.

## Verification

Run node supabase/tests/schema.cjs against the isolated in-memory database. It checks concurrent admission, eligibility, weekly exhaustion, no carryover, and settlement across a reset. In the Flutter test suite test/coach_test.dart covers the free-tier exhausted state and premium consent. Hosted synthetic inference validated all three response types. No production load test was run.
