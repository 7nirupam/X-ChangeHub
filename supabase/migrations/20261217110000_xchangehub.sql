-- Fresh target only. Server writes use verified identities and service_role.
create table public.profiles (
 id uuid primary key references auth.users on delete cascade,
 display_name text not null, bio text, avatar_path text,
 teaches text[] not null default '{}', learns text[] not null default '{}',
 discoverable boolean not null default false, created_at timestamptz not null default now()
);
create index profiles_teaches on public.profiles using gin(teaches);
create index profiles_learns on public.profiles using gin(learns);
create table public.identity_map (
 user_id uuid primary key references public.profiles on delete cascade,
 firebase_uid text unique not null
);
create table public.staff_roles (
 user_id uuid primary key references public.profiles on delete cascade,
 role text not null check(role in ('admin','editor','support'))
);
create table public.audit_log (
 id uuid primary key default gen_random_uuid(), actor uuid, action text not null,
 target text not null, created_at timestamptz not null default now()
);
create table public.skill_exchanges (
 id uuid primary key default gen_random_uuid(), requester_id uuid not null references public.profiles,
 teacher_id uuid not null references public.profiles, skill text not null,
 status text not null default 'pending' check(status in ('pending','accepted','inProgress','completed','declined','cancelled','rejected')),
 scheduled_at timestamptz, details jsonb not null default '{}', created_at timestamptz not null default now(),
 check(requester_id<>teacher_id)
);
create index exchanges_by_teacher on public.skill_exchanges(teacher_id,status);
create index exchanges_by_requester on public.skill_exchanges(requester_id,status);
create table public.batches (
 id uuid primary key default gen_random_uuid(), teacher_id uuid not null references public.profiles,
 title text not null, details jsonb not null default '{}', active boolean not null default false
);
create index batches_by_teacher on public.batches(teacher_id);
create table public.batch_members (
 batch_id uuid references public.batches on delete cascade, user_id uuid references public.profiles on delete cascade,
 confirmed boolean not null default false, primary key(batch_id,user_id)
);
create index batch_members_by_user on public.batch_members(user_id);
create table public.chats (
 id uuid primary key default gen_random_uuid(), created_at timestamptz not null default now()
);
create table public.chat_members (
 chat_id uuid references public.chats on delete cascade, user_id uuid references public.profiles on delete cascade,
 primary key(chat_id,user_id)
);
create index chat_members_by_user on public.chat_members(user_id);
create table public.messages (
 id uuid primary key default gen_random_uuid(), chat_id uuid not null, sender_id uuid not null,
 body text not null check(length(btrim(body)) between 1 and 10000),
 created_at timestamptz not null default now(),
 foreign key(chat_id,sender_id) references public.chat_members(chat_id,user_id)
);
create index messages_by_chat on public.messages(chat_id,created_at desc);
create index messages_by_sender on public.messages(chat_id,sender_id);
create table public.plans (
 id text primary key, title text not null, amount_paise integer not null check(amount_paise>=0),
 days integer check(days>0), active boolean not null default false
);
create table public.listings (
 id uuid primary key default gen_random_uuid(), kind text not null, title text not null,
 description text not null, starts_at timestamptz, capacity integer check(capacity>0),
 amount_paise integer not null default 0 check(amount_paise>=0), premium_only boolean not null default true,
 published boolean not null default false, updated_at timestamptz not null default now()
);
create table public.listing_content (
 listing_id uuid primary key references public.listings on delete cascade, content jsonb not null
);
create table public.payments (
 id text primary key, user_id uuid not null references public.profiles, plan_id text references public.plans,
 listing_id uuid references public.listings, amount_paise integer not null check(amount_paise>0),
 provider_capture text unique, state text not null default 'pending' check(state in ('pending','captured','review','failed','refunded')),
 created_at timestamptz not null default now(), check(num_nonnulls(plan_id,listing_id)=1),
 check(state<>'captured' or provider_capture is not null)
);
create index payments_by_user on public.payments(user_id,created_at desc);
create index payments_by_plan on public.payments(plan_id);
create index payments_by_listing on public.payments(listing_id);
create table public.bookings (
 listing_id uuid references public.listings, user_id uuid references public.profiles,
 confirmed boolean not null default false, booked_at timestamptz not null default now(),
 primary key(listing_id,user_id)
);
create index bookings_by_user on public.bookings(user_id);
create table public.subscriptions (
 user_id uuid primary key references public.profiles on delete cascade, expires_at timestamptz not null
);
create table public.entitlements (
 user_id uuid references public.profiles on delete cascade, feature text, expires_at timestamptz not null,
 primary key(user_id,feature)
);
create table public.study_time (
 user_id uuid references public.profiles on delete cascade, day date,
 used integer not null default 0 check(used between 0 and 900),
 reserved_until bigint not null default 0, room text, last_request bigint not null default 0,
 primary key(user_id,day)
);
-- Owner-scoped records. JSON retains feature-specific fields during migration.
do $$
declare t text;
begin
 foreach t in array array['portfolio','reviews','learning_requests','freelance_projects','notifications',
 'reminders','verifications','reports','bans','career_paths','support_tickets','discussions'] loop
 execute format('create table public.%I (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references public.profiles on delete cascade,
 payload jsonb not null check(jsonb_typeof(payload)=''object''), created_at timestamptz not null default now())',t);
 execute format('create index on public.%I(user_id,created_at desc)',t);
 end loop;
end $$;
-- Scope grants to this migration only. Keep private content and administrative data server-only.
do $$
declare t text;
begin
 foreach t in array array['profiles','identity_map','staff_roles','audit_log','skill_exchanges','batches',
 'batch_members','chats','chat_members','messages','plans','listings','listing_content','payments',
 'bookings','subscriptions','entitlements','study_time','portfolio','reviews','learning_requests',
 'freelance_projects','notifications','reminders','verifications','reports','bans','career_paths',
 'support_tickets','discussions'] loop
 execute format('alter table public.%I enable row level security',t);
 execute format('revoke all on public.%I from public, anon, authenticated',t);
 execute format('grant select,insert,update,delete on public.%I to service_role',t);
 end loop;
 foreach t in array array['bookings','subscriptions','entitlements','study_time','notifications',
 'reminders','career_paths','support_tickets','chat_members','batch_members'] loop
 execute format('grant select on public.%I to authenticated',t);
 execute format('create policy own_rows on public.%I for select to authenticated using (user_id=(select auth.uid()))',t);
 end loop;
end $$;
grant select on public.profiles,public.skill_exchanges,public.messages,public.plans,public.listings to authenticated;
create policy visible_profiles on public.profiles for select to authenticated using(discoverable or id=(select auth.uid()));
create policy participants on public.skill_exchanges for select to authenticated
 using((select auth.uid()) in (requester_id,teacher_id));
create policy active_plans on public.plans for select to authenticated using(active);
create policy published_listings on public.listings for select to authenticated using(published);
create policy members_only on public.messages for select to authenticated using(
 chat_id in (select chat_id from public.chat_members where user_id=(select auth.uid())));
