# X-ChangeHub
Flutter/Firebase Auth + Firestore in lib/{screens,services,models}, legacy functions/ unchanged.
studio/ Node 22.23 Express + SQLite, public/ browser UI. See DEPLOY.md.
flutter pub get && flutter run -d chrome | flutter analyze | flutter test
cd studio && npm ci && npm test && npm start
Env names in studio/.env.example.
## Decisions
Docker VM serves Flutter web and authenticated browser rooms/checkout on one origin.
Server-owned SQLite for billing and roles because public Firestore users are client writable.
One monthly plan in INR. Shared local demo adapters only in development/test.
## Known issues
Baseline Flutter counter test fails. Flutter tooling auto-migrates platform files.
Existing Firestore batch membership and exchange writes need review before public launch.
## Phases
- [x] P0 baseline
- [ ] P1 video
- [ ] P2 payments
- [ ] P3 learning, events, mentors
- [ ] P4 admin/demo
- [ ] P5 ship
## Android preview
Native Flutter dashboard and Learn in lib/screens/growth. Test with flutter test --dart-define=HUB_PREVIEW=true.
Android debug only, ARM64 .preview ID. docs/QA.md has the test path. Original email login still uses Firebase.
Local packaging used a temporary Maven cache and aligned plugin builds to AGP 9.3.1/Kotlin 2.4.20 and older library SDKs to 36.
