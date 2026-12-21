# XchangeHub 3.0 · internal validation

Branch `feature/xchangehub-v3-redesign` starts at `c0fa7c8` on `feat/premium-track`. Confirm the actual deployed revision before release. See the [audit](../../REDESIGN_AUDIT.md) and [file inventory](files.txt).

## Try the Android preview

Install XchangeHub-3.0-Preview-arm64.apk on Android 7.0+ ARM64. Choose **Explore test app** for local data and simulated payments. Regular authentication still connects to Firebase. Avoid using it for test writes. The package com.xchangehub.xchangehub.preview updates the previous debug preview and can retain its local membership. The manifest still reports 1.0.0+5. The 3.0 label describes the design.

SHA-256 `ab05b7f1124f22de57b4cc11e0db66f81aecd341df49243c9fa780fe696d0bd0`

| Android | Previous | Redesign |
| --- | --- | --- |
| Sign in | [Before](before-login.png) | [After](after-login.png) |
| Guest dashboard | [Before](before-home.png) | [After](after-home.png) |

Also captured the [guest marketplace](after-market.png) and Chrome sign-in at [desktop](after-web.png) and [mobile width](after-web-mobile.png). The visual reference was missing. Review against the intended artwork before sign-off. The app uses the platform sans-serif, system theme and a custom painted illustration. There is no standalone settings route. Popular skills are curated. Peer suggestions reuse the first learning skill and the exact existing lookup. Ranking position is limited to the returned top 100.

## Evidence

- Flutter 3.50.1 and Dart 3.14.0. Online resolution stalled. Flutter pub get succeeded offline. Ran dart format on the project and reverted unrelated formatting in models, providers, services and app configuration.
- Strict Flutter analysis reported 138 informational findings including deprecations and style lints. No errors or warnings. Analysis passed with nonfatal infos. No lint rules relaxed in source.
- Default Flutter tests passed 6 with 6 preview-only skips. HUB_PREVIEW=true passed 12 of 12.
- Release web build passed. Local Chrome rendered sign-in at both widths. Agora fake camera and microphone mute checks passed at 480p and 720p.
- Android debug preview built using cached Gradle dependencies and a temporary local init script for repository and toolchain compatibility. APK v2 signature verified. Emulator install, launch and guest navigation passed. Repeat from a clean CI build before distributing.

## Regression gates

- [x] Local provider sign-in, profile load, name edit, save and sign-out.
- [x] Skill filtering, peer request action, introductory request payload, scheduling date, time and duration. All exchange status labels and participant details checked locally.
- [x] Fixture ranking order, position and XP display. Dark navigation at 320, 800 and 1280 logical pixels with reduced motion and 130% text at 320.
- [x] Guest group joining, roadmap, simulated membership, mentor booking, community, support and allowance boundary tests.
- [ ] Isolated Firebase project with two accounts. Verify existing account access, historical records, registration, edit persistence after restart and sign-out. Photo upload and password recovery were incomplete at baseline.
- [ ] Send, decline and accept from separate clients. Confirm reciprocal requirement after three introductory exchanges, active room access, completion, notifications, reviews, XP and leaderboard consistency across old and new clients. Check offline retries and denied permissions.
- [ ] Verify real marketplace posting, applications, group creation, board responses and video allowance enforcement in staging. Test device audio and camera, permissions, screen readers, keyboard traversal, large text and Safari. Guest data and fixture tests cannot establish these outcomes.

## Release and rollback

Keep production unchanged until the open gates pass and release is authorized. Compare the branch base with the deployed source, isolate unrelated premium work and retain the previous signed mobile build, source revision and web bundle. Use the existing signing identity, increment build numbers and disable preview. Start with internal distribution. Monitor launch failures, sign-in errors and exchange completion before widening rollout.

Publish web assets atomically. Revalidate HTML, bootstrap, service worker and unversioned scripts. Retain prior versioned assets for cached clients. Test a fresh browser and an existing session across upgrade and refresh. Preserve local account storage. On regression, restore the last verified web bundle, revalidate the entry files and refresh service worker caches. Pause mobile rollout and rebuild the last verified source with a higher build number. Keep old and new client data compatible. No database rollback or rules changes are needed for this UI branch.
