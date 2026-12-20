# Android push · build 16

Build 16 replaces the Firebase Functions sender with the Supabase mobile-push Edge Function. Firebase Auth identifies the caller and FCM delivers Android data messages. The previous Firebase announce endpoint and Firestore device collection are unused by this build. Do not deploy the older Firebase push triggers alongside this path.

## Operator checklist

1. Install build 16 on the sender and recipient phones with Google Play services. Sign in, permit notifications and return to the foreground. Use verified email addresses for targeted delivery. Registration refreshes on token or account changes and daily on app use.
2. In Admin → Activity → Push notifications leave Everyone off. Send a short test to your own verified email only. Check the notification shade and tap to open the app. Confirm sign-out suppresses later alerts for the old account.
3. Selected sends accept up to 25 verified emails. If any selected account has no matching registered device, the request queues nothing. Everyone targets registered devices, including accounts without verified emails. No messages are held for future installations.
4. Keep the composer open until it finishes paging. Retrying the same unchanged draft on that screen reuses the job ID. Closing the screen discards that ID. Inspect counts before sending a new campaign after a timeout. FCM acceptance does not confirm display. A network failure between acceptance and recording the outcome can cause duplicate submissions. The device reuses the event tag.
5. A committed skill exchange triggers a best-effort alert. The server reads the corresponding Firestore record with the caller's Firebase credentials. It checks the requester, recipient, pending status and creation time. The original in-app notice remains if push fails.

## Operations

The service account xch-push-sender has only cloudmessaging.messages.create in this project. Keep XCH_FCM_CREDENTIAL in Supabase secrets. Rotate using a replacement key, validate delivery and revoke the old key. Do not include private credentials in mobile builds or logs.

The service verifies Firebase ID tokens inside the function. Admin actions also require verified email and the staff access check. Only the service role can invoke the job RPC. Pages contain at most 40 devices. New jobs prune devices untouched for 45 days and jobs older than seven days. Up to five recent devices are retained per account. Job rows contain counts and an input fingerprint. No message text is stored in these tables.

Use aggregate counts only for routine diagnostics.

```sql
select count(*) as devices, count(distinct uid) as accounts from public.push_devices;
select created,accepted,failed,deadline from public.push_jobs order by created desc limit 10;
```

From supabase run node tests/mobile_push.cjs and deno test --node-modules-dir=none --allow-env tests. Use the Flutter announcement widget test to check confirmation and retry behavior. Validation-only FCM calls verify server authorization without sending user messages. A real Android phone with Google Play services is still necessary for receipt testing.
