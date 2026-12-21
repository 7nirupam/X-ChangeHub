# XchangeHub 1.0.1 · Android build 6

18 December 2026 · ARM64 · com.xchangehub.xchangehub.localrelease

The APK uses the previous local release certificate. SHA-256 checksum of the APK follows.

`fb38f5be19963d0b83d286e4ce8e7bb1a88b9cf2e64f34fcf95a726acfcb5d41`

## Deployment and functional checks

Both Supabase migrations and the staff, learning and razorpay-webhook functions were deployed. Firebase accepted the admin login, staff confirmed admin access, and the signed-in learning endpoint returned the isolated checkout flag. Razorpay created a ₹499 test order. No real charge or membership was issued. The release configuration passed 22 Flutter tests with three preview-only skips. Six Deno tests and the database suite passed, including replay and admin trial isolation.

To test checkout, sign in with the verified admin account, open the learner view from the admin video icon, select Learn, and choose the Razorpay test checkout. Use only test payment details. A successful test opens a local preview. Regular users cannot purchase real subscriptions in this build. Existing Premium members can book included sessions.

Pending physical-device verification covers Firebase reset email delivery and link completion, Razorpay checkout completion, provider webhook delivery and two-device Agora calls. The webhook endpoint was deployed. Its subscription in Razorpay was not confirmed.

## Local staging capacity

785,955 successful HTTP reads and zero errors in the measured run. Each row covers ten seconds with one outstanding request per client. The highest observed rate was 16,491 requests per second at 50 clients. At 200 clients throughput fell by about 23% and p95 latency rose to 23.20 ms. This is evidence of local saturation, not a production user limit.

| Clients | Completed | Errors | Requests/s | Median ms | p95 ms | p99 ms |
|---:|---:|---:|---:|---:|---:|---:|
The local Deno learning handler used a 12-connection PostgreSQL 17 pool and 10,000 synthetic profiles, tickets and posts. Half the requests read the community feed and half read personal support tickets. The client checked HTTP status and result size. The first setup attempt failed because the local server lacked Unix socket permission. After correcting that permission, all measured steps succeeded.

Synthetic identities and direct SQL replaced Firebase token verification and PostgREST. This excludes hosted networking, cold starts, writes, checkout, media and provider quotas. The production deployment received no load traffic. No hosted staging branch or second project was available. Hosted concurrency remains unknown.
