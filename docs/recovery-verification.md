# XchangeHub recovery verification, 21 December 2026

Local recovery checkout after build 17. Build 17 does not contain these fixes.

| Local check | Result |
| --- | --- |
| Flutter standard | 34 passed, 5 preview-only skipped |
| Flutter preview, growth and redesign suites | 9 passed, including all 5 preview-only cases |
| Dart analysis of lib and test | 0 errors, 0 warnings, 169 informational diagnostics |
| Supabase Deno tests | 14 passed with simulated external services |
| Node migration utilities | 5 passed |
| Firestore emulator | Original denial reproduced, both participants allowed with corrected writes, outsider denied |
| PGlite schema and mobile push | Passed permissions, quotas, all five graded stages, replay, registration and routing tests. Cleanup SQL ran directly without the hosted scheduler. |

## One device test pass

Use two consenting test accounts and phones. Use a verified test admin for staff screens. Keep payments disabled and send notifications only to the second test account.

1. Upgrade over build 17. Open online, reopen offline and reconnect. Verify startup recovery, sign-in, password reset email and return to the app.
2. Send a peer request. Verify the recipient gets the in-app alert and Android push. Accept and connect two-way audio and video. Verify notes, reporting without audio, hang-up and remaining time.
3. Complete one exchange from each role using two different accepted exchanges. Refresh both devices and verify the completion, rating, counters and portfolio. Retry and confirm no duplicate reward.
4. Open a Premium roadmap. Complete setup, create a lesson, answer one question and force-close. Check the same question and choices return. Repeat with an assignment draft. Sign out and confirm another account cannot see them.
5. Submit an incorrect quiz, retry, pass, submit evidence and reopen. Verify the next stop and previous feedback. Check all five stops, remaining tokens and mentor chat. Confirm a weekly reflection leaves the active mission intact.
6. Check graded progress on the second phone. Drafts, weekly practice ticks and reflections are device-local. Test free and expired access separately.
7. Review payment history without charging. Submit a support ticket, reply from admin, then verify the member sees the response. Check Operations and targeted push.

Live delivery, real mentor generation, hosted permissions, device upgrades and concurrent capacity remain unverified. No release or production deployment was performed.
