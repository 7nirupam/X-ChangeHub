# XchangeHub 3.0 · pre-change audit

Baseline c0fa7c8 on feat/premium-track, distinct from main. The deployed revision is unknown. The attachment contains written direction only. Use the palette and style brief and retain the exchange motif.

## Architecture
- Flutter stable 3.50.1, Dart 3.14.0. Material 3 and static AppTheme in lib/config/theme.dart, inline colors and fixed grids. Provider supplies AuthProvider and Growth. MaterialApp uses splash, named login/register/home/matches routes, pushed pages, an IndexedStack and modal dialogs.
- Firebase initializes with platform options in main. Email/password, auth state and sign-out use Firebase Auth. UserService loads Firestore profiles by UID. Signed-in role and membership checks involve services, Firestore rules and a separate authenticated Studio API. Repository rules permit broad user writes. Do not infer deployed rules or change them here.
- lib/models and lib/services cover users, skill_exchanges, portfolio, reviews, notifications, freelance_projects, learning_requests, batches and payments. Enhancement services also reference chats/messages, reminders, reports, bans and verifications. Queries include exact skillsToTeach array membership, teacher/requester and status streams, ordered dates and descending xpPoints. No match score. Three introductory requests may omit the reciprocal skill. Preserve status strings, scheduling, ratings and rewards.
- Local image selection exists, but edit profile lacks a completed Firebase Storage upload. No active client storage dependency. Legacy functions directory and Node Studio (SQLite, Gemini, Razorpay, Agora, mail) are outside UI scope. Growth preview uses device storage only for its test features. Regular sign-in still reaches Firebase.
- Android uses Gradle 9.5, AGP 9.3.1, explicit Firebase options and camera/audio permissions. Preview has its own debug ID. iOS project targets 13.0, no tracked Runner Google plist, camera/mic usage strings missing. Web uses Flutter bootstrap and hash navigation. Docker serves web and Studio. Firebase configuration includes functions.
- Tests cover preview flows and launch failures. Studio CI runs Flutter, Node, Playwright and Docker. Older Dart-only CI may not resolve Flutter. No isolated production-equivalent authentication fixture configured.

## Surface inventory
Splash, login, register, dashboard, Explore, peer matching, exchanges and request/schedule/rating dialogs, notifications, profile/edit/privacy, portfolio, leaderboard, marketplace/project details/post/applicants, mini group browse/create/details, learning board browse/post, learning hub, career onboarding, roadmap, resources, discussions, support, checkout and study rooms. Guest preview has separate peers, marketplace and account views. Exchange details currently live in cards. No standalone settings page. Shared widgets include NotificationIcon, review stats/dialogs, exchange dialogs, tiles and banners.

## Migration
1. Keep AppTheme entry points and add semantic tokens, dark theme, shared components, breakpoints and reduced motion.
2. Adapt home shell, dashboard and matching, then exchange cards/details and profile. Reuse current services, no extra matching algorithm.
3. Apply the same language to secondary flows, auth and feedback states. Check long text and dark contrast.
4. Validate with isolated fixtures and Android preview, web and available Apple tooling. Keep production workflows gated on isolated acceptance. No deployment, schema, rules or production data changes.
