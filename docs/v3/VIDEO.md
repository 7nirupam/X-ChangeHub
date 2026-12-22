# Exchange video · deployment record

## Current status

The signed-in Android build uses HUB_FIREBASE_RTC=true. The previous preview remains available. Both share the same preview package. Guest camera checks and simulated plans never grant paid access. Regular authentication still points to the actual project. Do not create test records there.

On December 17 the Firebase CLI listed no deployed functions for xchangehub-f61be. The billing API returned billingEnabled=false. Deployment remains pending. No certificate or temporary token was committed or provisioned. The live rules differ from firestore.rules. No live match was found for rtc_usage or a root wildcard that would grant client access. Do not deploy the repository rules over this project.

## Call path

1. Both participants open Exchange → Active → Join peer video call on the same accepted or in-progress exchange. They grant camera and microphone permission. This is a joinable room without incoming call notifications.
2. Android submits the exchange ID and its Firebase ID token to exchangeVideo in asia-south1. The server checks revocation and membership at each issue. Both participants get a shared channel with distinct RTC user IDs. The publisher grant authorizes media. RTM is unnecessary.
3. The server reserves time transactionally in rtc_usage under a hashed account identifier. Daily counters reset at midnight IST. A free grant reserves up to 60 seconds including waiting time. Early exit can leave the last interval charged. Renewals only charge the extension. A concurrent free room is blocked during the reservation. Premium grants last up to 120 seconds and renew without a daily limit while eligible. No call recordings are created by this implementation.
4. Existing browser rooms still use Studio. SHARED_VIDEO_USAGE=1 enables the common transaction and channel scheme in Studio. The Studio account route copies the server-owned subscription expiry to premiumUntil on refresh. Without an expiry the function treats callers as free. A simulated payment cannot upgrade real video.

## Activation and rollback

- Confirm Blaze billing and cost monitoring. The function scales from zero to two instances. This is not a spending cap. Review Agora charges independently. Confirm Firestore access for the function identity and denial of direct client access to rtc_usage. Review existing exchange creation and membership rules before a broad rollout.
- Rotate the disclosed Agora certificate and invalidate the temporary credential. Use a secured Agora project. Store the replacement at the masked Firebase CLI prompt with `firebase functions:secrets:set AGORA_CERTIFICATE --project xchangehub-f61be`. Never pass the certificate as a command argument or Dart define.
- Install dependencies in rtc-functions with Node 24 and npm ci. Run npm test. Target only the isolated codebase from the repository root with `firebase deploy --only functions:rtc --project xchangehub-f61be`. Leave legacy functions, hosting, indexes and rules untouched. Verify unsigned requests receive 401. Verify real authenticated requests using an isolated staging project first.
- For web interoperability use the same secured Agora app and new certificate on Studio. Deploy shared-video.js with access.js, enable shared usage and refresh paid accounts before rollout. Cut over at midnight IST with no calls in progress to avoid a second daily allowance when switching from SQLite. Old and new channel schemes cannot interoperate during rollout.
- Verify two distinct test accounts on physical devices. Check both directions of media, mute, switch camera, leave, background, rejoin, renewal, invalid member, completed status, Premium expiry, exhausted allowance and web interoperability. Check iOS permission macros and platform setup separately. Local checks use synthetic keys and fixtures and cannot establish live media delivery.
- To roll back, return clients to the previous build without HUB_FIREBASE_RTC, coordinate Studio rollback and disable access to the new endpoint. Keep usage records intact. Existing grants expire within two minutes. Do not roll back by changing exchange records or user accounts.

## Test artifact

XchangeHub-3.0-Agora-Test-arm64.apk · Android 7+ · debug preview · SHA-256 `0c4f0f1d1c602c0101e66db6e61108025c4adab209d2246989ae8ed97dc5ceef`. Signature v2 verified. This build requires a live signer for real peer calls. The earlier emulator check covered the UI preview only.

Local checks passed for 14 Flutter tests with both build flags, five RTC tests including an anonymous HTTP request, and 11 Studio tests. Studio smoke covered exchange, checkout, learning, bookings, support and admin. Static analysis reported 140 informational findings with no warnings or errors.
