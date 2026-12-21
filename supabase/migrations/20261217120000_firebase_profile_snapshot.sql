-- Preserve original typed fields privately, including XP, ratings, verifiedSkills
-- and badges. These legacy claims never confer account verification or privileges.
alter table public.identity_map
  add column firebase_profile jsonb check(jsonb_typeof(firebase_profile)='object'),
  add column firebase_created_ms bigint,
  add column imported_at timestamptz not null default now();
