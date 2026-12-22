# Premium Studio · local demo and staged deployment

Use Linux x86-64 with Docker Compose v2+, Flutter stable (Dart >=3.10.3), Node 22.23, Chrome and Caddy. Use a domain with DNS pointing at the VM and ports 80 and 443 available. Run from the branch root. No live billing.

## Verify locally
```sh
flutter pub get
flutter analyze --no-fatal-infos
flutter test
flutter build web
(cd studio && npm ci && npm run lint && npm test && npm run smoke)
```

## Run the local Premium demo

On macOS, open **Start Premium Demo.command** after building the web release. Alternatively run the following from the repository root.

```sh
docker compose -p xchangehub-preview -f compose.local.yaml up --build -d --wait
curl -fsS http://127.0.0.1:8791/health
```

Open [Studio](http://127.0.0.1:8791/studio/) and select **Demo login · learner**. Select the prepaid plan and simulate capture. Check payment history, create a career plan, adapt it, try learning resources, post a project question, book a workshop or mentor and request support. Reload the page to switch users. The demo uses an in-memory database, simulated identity, AI, checkout and video. Room times are relaxed for demo accounts. No Firebase or provider keys are mounted.

For a clean demo after testing, restart the container with `docker compose -p xchangehub-preview -f compose.local.yaml restart`. Stop it with `docker compose -p xchangehub-preview -f compose.local.yaml down`. Without Docker, run `cd studio && npm run local` after npm ci, with the same port free.

## Before external testing

Firebase CLI login alone does not provide a Studio host. This service needs a single persistent SQLite volume and an HTTPS endpoint. Use a dedicated staging Firebase project, a staging Flutter configuration targeting that same project, test provider credentials and separate storage. The default Flutter configuration points to the existing live project. Never use that configuration for staging writes.

Set STUDIO_ORIGIN to the HTTPS origin, FIREBASE_PROJECT_ID to the staging project and RAZORPAY_MODE to test. SHARED_VIDEO_USAGE=1 enables the shared Firestore allowance. Use the same Agora project on both sides and a rotated certificate. The app and server share the room naming scheme in rtc-functions/access.js. See [video setup](docs/v3/VIDEO.md). Paid online sessions open 15 minutes early and close 120 minutes after each scheduled start by default. Set SESSION_WINDOW_MINUTES between 15 and 720 to adjust the end. Offline meetups have no room.

## Prepare the VM
1. Check out this branch on the VM and run the Flutter build above. Confirm the staging project and authorized domain. Review Firestore rules before public traffic. Provide a service account for that same project with Firebase Auth user lookup and Firestore access for exchange and batch reads plus rtc_usage reads and writes. Mount its JSON outside Git at /etc/xchangehub/firebase.json, readable by container UID 1000 only.
2. Run `cp studio/.env.example studio/.env && chmod 600 studio/.env` and fill the provider settings. Use an Agora secured project with App Certificate and co-host authentication enabled for live audience restrictions. Provide Gemini access, a tested model ID and an SMTP connection URL plus sender. Configure Razorpay test keys, auto-capture, and a payment.captured webhook at https://YOUR_DOMAIN/api/webhook with its own shared signing secret. Plans seed on first startup. Renewal is manual. Checkout requires verified Firebase email for tickets.
3. Build and start only when ready. Replace the sample hostname with your own. The Caddy example assumes a dedicated VM.
```sh
docker compose config -q
docker compose build
docker compose run --rm --no-deps hub npm run preflight
docker compose up -d
curl -fsS http://127.0.0.1:8080/health
printf '%s\n' 'hub.example.org {' '  reverse_proxy 127.0.0.1:8080' '}' | sudo tee /etc/caddy/Caddyfile >/dev/null
sudo systemctl reload caddy
curl -fsS https://hub.example.org/health
```
4. Assign roles using known Firebase UIDs. Users default to user. Admin manages the catalog from Premium. Demo records stay separate.
```sh
docker compose exec hub node role.js ADMIN_FIREBASE_UID admin
docker compose exec hub node role.js MENTOR_FIREBASE_UID mentor
```
5. Follow docs/QA.md. Mobile Flutter builds need `--dart-define=STUDIO_ORIGIN=https://hub.example.org`. Web defaults to its own origin. A single-use ticket expires after 60 seconds. Studio sessions expire after 12 hours or server restart. Reopen from Flutter.

## Operations
Keep one replica. SQLite tables initialize on startup. Back up the entire studio volume while stopped before upgrades. Restore that volume with the previous image to roll back. Never use compose down -v for upgrades. Monitor rejected captures and mail retry logs. Seats are reserved for 15 minutes. Reconcile late payments that hit a full room manually in Razorpay. Review draft policies, tax, cancellations, security and data retention before public sales. Test credentials and live credentials must never share a database. The server records the billing mode and refuses mismatches. Live mode requires explicit live configuration, a matching credential for the live project and a separate clean billing database on first activation. The preflight checks configuration locally. It does not validate provider availability or permissions.

## Release checklist

- Complete the [two-device tests](docs/QA.md) in staging, including real sandbox checkout cancellation, webhook replay, expiry, two accounts racing for the last seat, SMTP delivery, Gemini failures and real RTC renewal.
- Confirm late captures produce a payment review and a support reference. Review with the payment provider and reconcile manually. There is no automatic refund workflow.
- Approve the draft policies and verify the selected mobile distribution and billing arrangement before accepting money. Publish only under separate authorization. Never deploy the repository Firestore rules over the live rules as part of this rollout.
- For rollback after a real charge, pause new purchases, preserve the current payment ledger and reconcile provider events before any database restore. Prefer a compatible earlier image with the current data.
