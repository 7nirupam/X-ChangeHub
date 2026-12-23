alter table public.group_events add column state text not null default 'published' check(state in ('published','draft','cancelled'));
grant select(state) on public.group_events to service_role;
create table public.event_roles(
 event_id uuid references public.group_events on delete cascade,
 member uuid references auth.users on delete cascade,
 kind text not null check(kind in ('speaker','moderator','muted','audience','removed')),
 primary key(event_id,member)
);
alter table public.event_roles enable row level security;
revoke all on public.event_roles from public,anon,authenticated;
create or replace function public.group_event(actor uuid,verified_email text,staff boolean,cmd jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 op text:=cmd->>'op'; item uuid:=(cmd->>'id')::uuid; e public.group_events;
 addr text:=lower(coalesce(verified_email,''));
 allowed boolean:=addr in ('tejasbarguje272@gmail.com','kumbhar2706@gmail.com','xchangehub.in@gmail.com');
 paid boolean:=exists(select 1 from public.subscriptions where user_id=actor and expires_at>now());
 role_name text; target uuid; chosen text:=cmd->>'role'; recipient text;
 host boolean; attendance text; result jsonb;
begin
 if actor is null then return '{"status":403}'; end if;
 if op in ('directory','role','cancel','unpublish','republish','delete','manage') and (not coalesce(staff,false) or addr='') then return '{"status":403}';end if;
 if op='publish' then
  if not coalesce(staff,false) or addr='' then return '{"status":403}';end if;
  insert into public.group_events(id,creator,title,details,kind,audience,mode,venue,starts,ends,presenter)
  values(item,actor,btrim(cmd->>'title'),btrim(cmd->>'details'),cmd->>'kind',cmd->>'audience',cmd->>'mode',
    btrim(cmd->>'venue'),(cmd->>'starts')::timestamptz,(cmd->>'ends')::timestamptz,lower(btrim(cmd->>'presenter')))
  on conflict(id) do nothing returning nullif(presenter,'') into recipient;
  select * into e from public.group_events where id=item;
  if e.state<>'published' or e.creator<>actor then return '{"status":409}';end if;
  return jsonb_build_object('id',e.id,'invite',recipient,'notify',e.audience='All' and not e.notified,'title',e.title);
 elsif op='notified' and staff then
  update public.group_events set notified=true where id=item and creator=actor;
  return '{"ok":true}';
 elsif op in ('list','manage') then
  select coalesce(jsonb_agg(row_to_json(v) order by v.starts),'[]') into result from (
   select g.state,g.id,g.kind,g.title,g.details,g.audience,g.mode,g.venue,g.starts,g.ends,r.mode as attending,
    g.mode<>'In person' and addr<>'' and case when er.kind is null then allowed or addr=g.presenter else er.kind in ('speaker','muted') end as host,
    now() between g.starts and g.ends as live,
    g.creator=actor and not g.notified and g.audience='All' as pending
   from public.group_events g left join public.event_guests r on r.event_id=g.id and r.member=actor
   left join public.event_roles er on er.event_id=g.id and er.member=actor
   where (op='manage' or (g.state='published' and er.kind is distinct from 'removed')) and g.ends>now() and (item is null or g.id=item)
    and (op='manage' or (addr<>'' and er.kind in ('speaker','moderator','muted')) or g.audience='All' or paid or allowed or (addr<>'' and addr=g.presenter) or g.creator=actor)
   order by g.starts limit 100) v;
  return jsonb_build_object('items',result,'presenter',allowed);
 end if;
 if op in ('cancel','delete','unpublish','republish','role') then
  select * into e from public.group_events where id=item for update;
 else
  select * into e from public.group_events where id=item for share;
 end if;
 if not found then return '{"status":404}';end if;
 if op='delete' then
  delete from public.group_events where id=item; return '{"ok":true}';
 elsif op in ('cancel','unpublish','republish') then
  if e.state='cancelled' or (op='republish' and e.state<>'draft') or (op='unpublish' and e.state<>'published') then return '{"status":409}';end if;
  update public.group_events set state=case op when 'cancel' then 'cancelled' when 'unpublish' then 'draft' else 'published' end where id=item;
  return '{"ok":true}';
 elsif op='directory' then
  select coalesce(jsonb_agg(row_to_json(v)),'[]') into result from (
   select u.id,p.display_name as name,u.email,g.mode as rsvp,coalesce(r.kind,case when lower(u.email) in (e.presenter,'tejasbarguje272@gmail.com','kumbhar2706@gmail.com','xchangehub.in@gmail.com') then 'speaker' else 'audience' end) as role
   from auth.users u join public.profiles p on p.id=u.id
   left join public.event_guests g on g.member=u.id and g.event_id=item
   left join public.event_roles r on r.member=u.id and r.event_id=item
   where strpos(lower(coalesce(u.email,'')||' '||p.display_name),lower(coalesce(cmd->>'q','')))>0
   order by r.kind is null,g.mode is null,p.display_name,u.id limit 50) v;
  return jsonb_build_object('items',result);
 elsif op='role' then
  target:=(cmd->>'member')::uuid;
  select email into recipient from auth.users where id=target;
  if recipient is null or e.state='cancelled' or e.mode='In person' or chosen is null or chosen not in ('speaker','moderator','muted','audience','removed') then return '{"status":400}';end if;
  if chosen='muted' and not exists(select 1 from public.event_roles where event_id=item and member=target and kind='speaker') and lower(recipient) not in (e.presenter,'tejasbarguje272@gmail.com','kumbhar2706@gmail.com','xchangehub.in@gmail.com') then return '{"status":400}';end if;
  insert into public.event_roles values(item,target,chosen) on conflict(event_id,member) do update set kind=excluded.kind;
  return jsonb_build_object('ok',true,'invite',case when chosen in ('speaker','moderator') then recipient end,'title',e.title);
 end if;
 if e.state<>'published' or now()>=e.ends then return '{"status":404}';end if;
 select kind into role_name from public.event_roles where event_id=item and member=actor;
 if role_name='removed' then return '{"status":403}';end if;
 if role_name is not null and addr='' then role_name:='audience';end if;
 if op='hide' then
  if role_name is distinct from 'moderator' and not coalesce(staff,false) then return '{"status":403}';end if;
  delete from public.event_comments where event_id=item and id=(cmd->>'comment')::bigint;
  return '{"ok":true}';
 end if;
 if op='retry' and staff and actor=e.creator then
  return jsonb_build_object('id',e.id,'notify',e.audience='All' and not e.notified,'title',e.title);
 end if;
 host:=e.mode<>'In person' and case when role_name is null then allowed or (addr<>'' and addr=e.presenter) else role_name in ('speaker','muted') end;
 if not host and role_name is distinct from 'moderator' and not paid and e.audience='Premium' then return '{"status":403}';end if;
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
 if op='grant' then return jsonb_build_object('host',host,'muted',role_name is not distinct from 'muted','expires',floor(extract(epoch from e.ends)));end if;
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
 return jsonb_build_object('items',result,'host',host,'muted',role_name is not distinct from 'muted','moderator',role_name is not distinct from 'moderator');
exception when data_exception or integrity_constraint_violation then return '{"status":400}';
end $$;
revoke execute on function public.group_event(uuid,text,boolean,jsonb) from public,anon,authenticated;
grant execute on function public.group_event(uuid,text,boolean,jsonb) to service_role;
