# Premium and session rollout

## Scope

Firebase Auth owns sign-in, email verification and password reset. Firebase ID tokens are verified in the Supabase functions and mapped to a local profile. Existing exchange and batch membership still comes from Firestore. The Flutter mobile build uses Supabase unless a Studio origin is configured. Studio has a separate database and its memberships do not transfer to Supabase.

These changes are local. No environment has been upgraded and existing APKs still use the previous behavior. The last synthetic database run preceded the billing and moderation changes. It cannot establish launch capacity.

## Booking rules

- The server checks Premium at reservation time. A confirmed place remains valid after Premium expires. A host does not use a seat. Price and capacity come from the database. One reservation per member and session.
- A free account can book a zero-priced session. Other sessions require payment confirmation. Unpaid reservations hold seats for up to 15 minutes or until the session starts. Closed or expired checkout screens do not confirm access.
- An admin creates a workshop, online meetup, training session or mentorship under Content and enables booking. The creator hosts through the learner view. The listing title and details are public. Keep private links out of both fields. Mentorship has one attendee. Booked sessions are locked against edits while cancellation and refund handling remain manual.
- The default room window runs from 15 minutes before start until two hours after start. Event attendees receive subscriber tokens. Mentorship permits both participants to publish. Confirm Agora co-host authentication before relying on subscriber enforcement.
- An interrupted payment can be reconciled from Payment history. A late or conflicting capture creates a support ticket for manual review. Check provider records before resolving it. A support reply does not issue a refund.

## Staging configuration

Use a separate Supabase staging project with non-production profiles, verified Firebase identity mappings and the Agora configuration. Do not apply the sandbox configuration to the production project. Set a distinct Firebase project in the function issuer, audience and Firestore paths if isolating Firebase too. Do not copy production identities into staging.

Apply migrations in order, including 20261218090000_premium.sql and 20261218100000_sessions.sql. The local secret file is outside the repository at ~/.config/xchangehub/razorpay-test.env. Rotate shared test credentials before use. The webhook signing secret is separate from the API secret. Never bundle these secrets in Flutter.

Deploy learning, staff, my-profile and razorpay-webhook with gateway JWT verification disabled only for these functions. Learning, staff and profile perform Firebase verification internally. The webhook verifies its own signature against the raw request body. Configure Razorpay test mode with automatic capture and payment.captured delivered to the staging project's /functions/v1/razorpay-webhook. Configure its signing secret from the local secret file. The Flutter build uses --dart-define=XCH_SUPABASE_HOST=STAGING_REF.supabase.co without a Studio override. Never point an existing production app at a new backend without migrating its identities and roles.

## Remaining release work

Live Razorpay is disabled. Live credentials, provider configuration, refund and dispute reconciliation, billing support procedures, platform payment requirements and deployment need review before accepting money. No provider calls, functional tests or capacity checks were performed after the instruction to stop testing. The current roadmap generator still uses templates. Do not market those as AI-generated guidance. Support and community updates require refresh and do not include push delivery.
