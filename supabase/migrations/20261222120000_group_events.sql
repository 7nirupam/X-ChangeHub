-- Only the authenticated Edge Function may invoke the event API.
create table public.group_events (
 id uuid primary key, creator uuid not null references auth.users,
 title text not null check(length(title) between 1 and 100),
 details text not null check(length(details)<=1200),
 kind text not null check(kind in ('Meetup','Conference','Live stream')),
 audience text not null check(audience in ('All','Premium')),
 mode text not null check(mode in ('Virtual','In person','Hybrid')),
 venue text not null check(length(venue)<=240),
 starts timestamptz not null, ends timestamptz not null,
 presenter text not null, notified boolean not null default false,
 check(ends>starts and ends<=starts+interval '12 hours'),
 check(mode='Virtual' or venue<>''),
 check(kind<>'Live stream' or mode='Virtual')
);
create index group_events_start on public.group_events(starts);
create table public.event_guests (
 event_id uuid references public.group_events on delete cascade,
 member uuid references auth.users on delete cascade,
 mode text not null check(mode in ('Virtual','In person')),primary key(event_id,member)
);
create table public.event_comments (
 id bigint generated always as identity primary key,
 event_id uuid references public.group_events on delete cascade,
 member uuid references auth.users on delete cascade,
 body text not null check(length(body) between 1 and 360),
 sent timestamptz not null default now(), presenter boolean not null
);
create index event_comments_feed on public.event_comments(event_id,id);
create index event_comments_rate on public.event_comments(event_id,member,sent);
alter table public.group_events enable row level security;
alter table public.event_guests enable row level security;
alter table public.event_comments enable row level security;
revoke all on public.group_events,public.event_guests,public.event_comments from public,anon,authenticated;
grant select (id,title,starts,ends,kind,mode,audience) on public.group_events to service_role;

create function public.group_event(actor uuid,verified_email text,staff boolean,cmd jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 op text:=cmd->>'op'; item uuid:=(cmd->>'id')::uuid; e public.group_events;
 addr text:=lower(coalesce(verified_email,''));
 allowed boolean:=addr in ('tejasbarguje272@gmail.com','kumbhar2706@gmail.com','xchangehub.in@gmail.com');
 paid boolean:=exists(select 1 from public.subscriptions where user_id=actor and expires_at>now());
 host boolean; attendance text; result jsonb;
begin
 if actor is null then return '{"status":403}'; end if;
 if op='publish' then
  if not coalesce(staff,false) or addr='' then return '{"status":403}';end if;
  insert into public.group_events(id,creator,title,details,kind,audience,mode,venue,starts,ends,presenter)
  values(item,actor,btrim(cmd->>'title'),btrim(cmd->>'details'),cmd->>'kind',cmd->>'audience',cmd->>'mode',
    btrim(cmd->>'venue'),(cmd->>'starts')::timestamptz,(cmd->>'ends')::timestamptz,lower(btrim(cmd->>'presenter')))
  on conflict(id) do nothing;
  select * into e from public.group_events where id=item;
  if e.creator<>actor then return '{"status":409}';end if;
  return jsonb_build_object('id',e.id,'notify',e.audience='All' and not e.notified,'title',e.title);
 elsif op='notified' and staff then
  update public.group_events set notified=true where id=item and creator=actor;
  return '{"ok":true}';
 elsif op='list' then
  select coalesce(jsonb_agg(row_to_json(v) order by v.starts),'[]') into result from (
   select g.id,g.kind,g.title,g.details,g.audience,g.mode,g.venue,g.starts,g.ends,r.mode as attending,
    g.mode<>'In person' and (allowed or (addr<>'' and addr=g.presenter)) as host,
    now() between g.starts and g.ends as live,
    g.creator=actor and not g.notified and g.audience='All' as pending
   from public.group_events g left join public.event_guests r on r.event_id=g.id and r.member=actor
   where g.ends>now() and (item is null or g.id=item)
    and (g.audience='All' or paid or allowed or (addr<>'' and addr=g.presenter) or g.creator=actor)
   order by g.starts limit 100) v;
  return jsonb_build_object('items',result);
 end if;
 select * into e from public.group_events where id=item;
 if not found or now()>=e.ends then return '{"status":404}';end if;
 if op='retry' and staff and actor=e.creator then
  return jsonb_build_object('id',e.id,'notify',e.audience='All' and not e.notified,'title',e.title);
 end if;
 host:=e.mode<>'In person' and (allowed or (addr<>'' and addr=e.presenter));
 if not host and not paid and e.audience='Premium' then return '{"status":403}';end if;
 if op='rsvp' then
  attendance:=cmd->>'mode';
  if attendance not in ('Virtual','In person') or e.mode not in ('Hybrid',attendance) then return '{"status":400}';end if;
  insert into public.event_guests values(item,actor,attendance)
  on conflict(event_id,member) do update set mode=excluded.mode;
  return '{"ok":true}';
 end if;
 if now()<e.starts or e.mode='In person' or (not host and not exists(
  select 1 from public.event_guests where event_id=item and member=actor and mode='Virtual'
 )) then return '{"status":403}';end if;
 if op='grant' then return jsonb_build_object('host',host,'expires',floor(extract(epoch from e.ends)));end if;
 if op='comment' then
  perform pg_advisory_xact_lock(hashtextextended(actor::text,1));
  if exists(select 1 from public.event_comments where event_id=item and member=actor and sent>now()-interval '3 seconds')
   then return '{"status":429}';end if;
  insert into public.event_comments(event_id,member,body,presenter) values(item,actor,btrim(cmd->>'body'),host);
 elsif op<>'feed' then return '{"status":400}';end if;
 select coalesce(jsonb_agg(row_to_json(v) order by v.id),'[]') into result from (
  select id,body,presenter,member=actor as mine,substr(md5(member::text||item::text),1,6) as alias
  from public.event_comments where event_id=item and id>coalesce((cmd->>'after')::bigint,0)
  order by id desc limit 50) v;
 return jsonb_build_object('items',result);
exception when data_exception or integrity_constraint_violation then return '{"status":400}';
end $$;
revoke execute on function public.group_event(uuid,text,boolean,jsonb) from public,anon,authenticated;
grant execute on function public.group_event(uuid,text,boolean,jsonb) to service_role;
