# Two-device acceptance
Use HTTPS, separate signed-in browsers, verified emails and test provider accounts. Record browser, clock, room ID and results without credentials.

- Accept and schedule a free exchange. Both peers open Join video. Check distinct camera tiles, mic mute, video toggle, desktop share and stop. Deny access, rejoin, switch networks and leave. Confirm camera indicators clear. Check a third account receives 403.
- Watch for three renewal cycles. Set FREE_MINUTES=2 on a test VM before opening a fresh exchange. Verify expiry and rejected rejoin. Restore 60. Confirm 480p for mixed plans and 720p for all-premium or purchased rooms.
- Enroll in a batch and join with its tutor. Test the configured cap using extra browser profiles. Confirm a removed member loses renewal. Check sampled usage after 45 seconds.
- Open pricing before purchase. Try a cancelled checkout. Complete a Razorpay test capture, replay delivery and verify a single expiry extension. Confirm unpaid accounts cannot request paths. Test generation, weekly feedback and the peer link.
- Register for a workshop and a training. Verify email confirmation and reminders. Check host publishing, audience subscribe-only and unregistered denial. Verify offline venue without video.
- Race two bookings for the same mentor slot. Only one should proceed. Verify both mentor and buyer can publish. Check support and admin roles, captured revenue and persistence after restart.
## Android preview

Build with `flutter build apk --debug --target-platform android-arm64 --dart-define=HUB_PREVIEW=true`. The preview flag is ignored outside debug builds. Use **Explore test app** on the login screen for local sample data. The email login still connects to Firebase and real exchanges. Use the guest path to avoid modifying live peer records.

1. Join a mini group and open a study room. Grant camera access. Confirm the countdown continues across guest rooms and after restarting the app.
2. Open Learn and simulate the ₹499 prepaid upgrade. Build a roadmap, reorder activities, submit a check-in, open resources and discover peers.
3. Save a discussion, send a test support request and book an event and a mentor slot. Check My bookings. Reset guest data under Profile.
4. Use a separate build with --dart-define=STUDIO_ORIGIN pointing to the HTTPS API and without HUB_PREVIEW for live acceptance. In production the server reserves up to 30 seconds per video grant, so early exits can use up to 30 extra seconds. Workshop and mentor tickets cover the purchased room independently.
## Android local release test

Build with HUB_TEST_RELEASE=true and HUB_FIREBASE_RTC=true using the local release application ID and signing key. Keep HUB_TEST_RELEASE disabled for distribution. Use two ARM64 Android devices on the same trusted private Wi-Fi network with client isolation off.

1. Open **Test Premium and video** on both devices. Use **Learn** to simulate a Premium purchase on one device. Check purchase history, a roadmap and a booking after restarting. Guest data stays on that device. No payment, AI request or staff notification is sent.
2. Tap the video icon on Home. Grant microphone and camera access. Choose **Create invitation** on one phone. Leave the screen open and enter the private invitation on the second phone within three minutes. Switching apps closes the session.
3. Tap **Join call**. Check both remote pictures and speak in each direction. Try mute, camera off, switching cameras and hang-up. Confirm the other side exits and the old invitation no longer works.
4. Repeat using two free guests and check the 15-minute allowance. Guest time is stored locally and is unsuitable for billing enforcement.

This uses WebRTC on a private LAN. Separately test authenticated Agora exchanges across networks with deployed token issuance, renewal and server quota enforcement before rollout. Never put an Agora certificate or temporary token in the APK.
## Signed-in profile bridge

Use the normal email sign-in button. Guest testing bypasses remote services. Firebase remains the sign-in and password-reset provider. The my-profile Edge Function verifies the original Firebase project's RS256 ID token and resolves the UID through identity_map. Deploy this function with --no-verify-jwt because the function validates the Firebase issuer, signature, expiry and audience itself. Never ship a server key in Flutter.

Profile name, image URL, bio and skill lists come from Supabase. Username, progress and discovery still use Firestore. On a service outage the app can load the Firebase copy. New account provisioning retries on the next load if there is no link. If provisioning stopped after the Auth insert, reconcile the private Firebase UID in app metadata with identity_map before retrying. Do not merge by email. Profile edits write Supabase first and Firestore second. Cross-service writes are not atomic. Older builds that edit Firestore alone can diverge.

Test with an isolated account. Confirm a Supabase-only display name appears on Home, then edit skills, restart and check both stores. Check invalid tokens return 401 and attempted ID or role overrides return 400. The original import script is a point-in-time migration with fixed inventory checks, not a background sync.
## Signed-in Android Learning Hub and Agora

The native app uses the Supabase learning function when STUDIO_ORIGIN is empty. Deploy learning with --no-verify-jwt because the shared Firebase verifier checks the Google signature, issuer, audience and expiry. Set AGORA_APP_ID and AGORA_APP_CERTIFICATE in Supabase function secrets. Rotate exposed certificates before public release. Test changes with deno test --node-modules-dir=none supabase/tests/*_test.ts and npm test from supabase/tests for PostgreSQL.

Sign into two different accounts and open Learn. Confirm the server plan and inspect Explore Premium in the test edition. This opens the local guest preview. Its simulated purchases do not upgrade either live account. Real checkout, AI generation and paid event delivery still require provider integration. No fictional events are published to the live catalog.

For calls, use Exchange → Active → Join peer video call on both sides of an accepted exchange. The server reads the current exchange through Firestore with the caller's Firebase token. Both members receive the same channel and distinct Agora user IDs. Verify remote camera changes and keep the session open beyond one minute for renewal. The shared allowance reserves up to 60 seconds per free grant, including unused time after an early hang-up. Only a real unexpired subscription removes the daily limit. Before general availability, harden Firestore exchange creation and participant edits to require mutual agreement.
## In-app staff console

Use normal email/password login. A linked admin must verify their Firebase email first. The verification screen can send the link and refresh the ID token. Keep the existing password. No staff credential is stored in Flutter. The staff Edge Function checks signed Firebase claims before calling the server-only staff_console function. Its gateway uses --no-verify-jwt because the shared verifier checks Firebase signatures. Membership is bound to the original UID, matching email and staff_roles row. Remove that row to revoke authorization. Never grant a role from a public profile.

Support shows the current response and ticket status. The latest response replaces the previous response. The learner sees it under Learn → Support requests. Members can be searched by name or email. Grants extend from the later of now and current expiry. Ending Premium does not trigger a payment refund. Content records are separate from paid ticket inventory. A published workshop, meetup or mentor announcement can include an HTTPS registration link. Drafts remain hidden. Members can refresh Learn to see changes. Activity lists the latest 50 administrative changes.

Test exchange requests with two accounts. A request and its recipient notification commit in one Firestore batch. In a running session the recipient sees a Review action. The bell retains the notification on later logins. Tapping an inbox request opens Pending. This is in-app delivery only.
## Call safety and challenges

Use two signed-in devices on the current Android build. Join the same accepted exchange. Declining recording must still allow a call and text-only report. With both participants opting in, verify that the buffer indicator turns on after peer identification. Check private notes on the same device and account after tapping Save and rejoining the exchange. Notes are local app preferences. They are not a shared document or an encrypted vault.

Report freezes up to 3 seconds of the remote participant's mono PCM audio in RAM and mutes the conversation while the dialog is open. Evidence upload requires an explicit attachment selection, two server-recorded consents and the same peer session. Cancel discards the snapshot. The existing admin shield opens Reports and Challenges. Reviewers must consider context including the language spoken. A clip from a client is not tamper-proof. No background investigation or automatic speech classification is performed. The system displays only account tenure and on-platform case history. A decision deletes the clip from the live report. A scheduled job clears expired clips every 15 minutes after the 7-day access window. Infrastructure backups have their own lifecycle.

A confirmed decision suspends access in the new app and Supabase learning, video renewal and profile endpoints. Existing Agora grants last through their short TTL. Legacy Firebase clients and direct Firestore access need separate enforcement before platform-wide rollout. In-app exchange alerts do not deliver background push.

Publish draft challenges from the shield. Learn → Skill challenges shows published scenarios. The answer key stays server-side. Check the first correct attempt awards 25 challenge points, retries never double-credit, and unpublishing hides the challenge without deleting points.
