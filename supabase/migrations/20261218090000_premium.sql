alter table public.payments add column provider_order text unique,
 add column hold_until timestamptz, add column plan_days integer,
 add column sandbox boolean not null default false;
alter table public.listings add column host_id uuid references public.profiles;
create index staff_name on public.profiles(display_name,id);
create index staff_tickets on public.support_tickets((coalesce(payload->>'status','Open')),created_at desc,id);
create index staff_materials on public.premium_materials(updated_at desc,id);
create index staff_audit on public.audit_log(created_at desc,id);
alter table public.discussions add column hidden boolean not null default false;
create unique index one_discussion_report on public.support_tickets(user_id,(payload->>'post')) where payload ? 'post';
create index community_replies on public.discussions((payload->>'parent'));
create index community_topics on public.discussions((payload->>'topic'),created_at desc,id) where payload->>'parent' is null;
create index community_feed on public.discussions((payload->>'topic'),(coalesce(payload->>'parent','')),created_at desc,id);
alter table public.support_tickets add column revision int not null default 0;
create table public.ticket_messages(
 id bigint generated always as identity primary key,
 ticket uuid not null references public.support_tickets on delete cascade,
 staff boolean not null, body text not null check(length(body) between 1 and 3000),
 sent timestamptz not null default now()
);
alter table public.ticket_messages enable row level security;
revoke all on public.ticket_messages from public,anon,authenticated;
create index ticket_thread on public.ticket_messages(ticket,id);
insert into public.ticket_messages(ticket,staff,body,sent)
 select id,true,payload->>'reply',coalesce((payload->>'repliedAt')::timestamptz,created_at)
 from public.support_tickets where length(payload->>'reply') between 1 and 3000;
create function public.ticket_page(t uuid,n int) returns jsonb language sql stable set search_path='' as $$
 select coalesce(jsonb_agg(to_jsonb(r) order by r.id desc),'[]') from
 (select id,staff,body,sent from public.ticket_messages where ticket=t order by id desc limit 26 offset greatest(n,0)) r
$$;
revoke all on function public.ticket_page(uuid,int) from public,anon,authenticated;
create or replace function public.staff_console(p_uid text,p_email text,p_verified boolean,p_command jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 section text:=coalesce(p_command->>'section','all');
 skip_rows int:=greatest(0,coalesce((p_command->>'offset')::int,0));
 q text:=lower(left(trim(coalesce(p_command->>'query','')),120));
 actor_id uuid; op text:=p_command->>'action'; target_id uuid; days int; msg text; status text;
begin
 select s.user_id into actor_id from public.staff_roles s
 join public.identity_map m on m.user_id=s.user_id
 join auth.users u on u.id=s.user_id
 where s.role='admin' and m.firebase_uid=p_uid and lower(u.email)=lower(p_email);
 if actor_id is null then return '{"access":"member"}'; end if;
 if p_verified is not true then return '{"access":"verify"}'; end if;
 if op='access' then return '{"access":"admin"}'; end if;
 if op='dashboard' then
 return jsonb_build_object('access','admin',
 'members',(select count(*) from public.profiles),
 'active',(select count(*) from public.subscriptions where expires_at>now()),
 'open',(select count(*) from public.support_tickets where coalesce(payload->>'status','Open')='Open'),
 'users',case when section in ('all','users') then coalesce((select jsonb_agg(to_jsonb(r)) from (
 select p.id,p.display_name as name,u.email,s.expires_at as expires,coalesce(s.expires_at>now(),false) as premium
 from public.profiles p join auth.users u on u.id=p.id left join public.subscriptions s on p.id=s.user_id
 where q='' or strpos(lower(concat_ws(' ',p.display_name,u.email)),q)>0
 order by p.display_name,p.id limit 26 offset skip_rows) r),'[]') else '[]'::jsonb end,
 'tickets',case when section in ('all','tickets') then coalesce((select jsonb_agg(to_jsonb(r)) from (
 select t.id,p.display_name as name,u.email,t.payload->>'message' as message,t.payload->>'reply' as reply,
 coalesce(t.payload->>'status','Open') as status,t.created_at as created,t.revision,t.payload->>'post' as post,
 (select d.payload->>'body' from public.discussions d where d.id=(t.payload->>'post')::uuid) as reported_body,
 (select d.hidden from public.discussions d where d.id=(t.payload->>'post')::uuid) as hidden
 from public.support_tickets t join public.profiles p on t.user_id=p.id join auth.users u on p.id=u.id
 where q='' or strpos(lower(concat_ws(' ',t.id,p.display_name,u.email,t.payload->>'message',coalesce(t.payload->>'status','Open'))),q)>0
 order by coalesce(t.payload->>'status','Open'),t.created_at desc,t.id limit 26 offset skip_rows) r),'[]') else '[]'::jsonb end,
 'materials',case when section in ('all','materials') then coalesce((select jsonb_agg(to_jsonb(r)) from (
 select m.*,l.id is not null as bookable,l.capacity,l.amount_paise
 from public.premium_materials m left join public.listings l on l.id=m.id
 where q='' or strpos(lower(concat_ws(' ',m.title,m.kind,m.details)),q)>0 order by m.updated_at desc,m.id limit 26 offset skip_rows) r),'[]') else '[]'::jsonb end,
 'activity',case when section in ('all','activity') then coalesce((select jsonb_agg(to_jsonb(r)) from (
 select a.action,a.target,a.created_at from public.audit_log a
 where q='' or strpos(lower(concat_ws(' ',a.action,a.target)),q)>0 order by a.created_at desc,a.id limit 26 offset skip_rows) r),'[]') else '[]'::jsonb end);
 end if;
 if op='thread' then
 return jsonb_build_object('access','admin','messages',public.ticket_page((p_command->>'id')::uuid,skip_rows));
 end if;
 target_id:=(p_command->>'id')::uuid;
 if op='grant' then
 days:=(p_command->>'days')::integer;
 if days is null or days not between 1 and 365 then raise exception 'Invalid duration'; end if;
 insert into public.subscriptions as s(user_id,expires_at) values(target_id,now()+days*interval '1 day')
 on conflict(user_id) do update set expires_at=greatest(now(),s.expires_at)+days*interval '1 day';
 elsif op='revoke' then
 update public.subscriptions set expires_at=now() where user_id=target_id and expires_at>now();
 if not found then raise exception 'No active subscription'; end if;
 elsif op='reply' then
 msg:=trim(p_command->>'reply'); status:=p_command->>'status';
 if msg is null or length(msg) not between 1 and 3000 or status is null or status not in ('Open','Resolved') then raise exception 'Invalid reply'; end if;
 update public.support_tickets set revision=revision+1,payload=payload||jsonb_build_object('reply',msg,'status',status,'repliedAt',now())
 where id=target_id and revision=coalesce((p_command->>'revision')::int,0);
 if not found then return '{"access":"admin","conflict":true}'; end if;
 insert into public.ticket_messages(ticket,staff,body) values(target_id,true,msg);
 if p_command ? 'hidePost' then
   update public.discussions set hidden=(p_command->>'hidePost')::boolean
    where id=(select (payload->>'post')::uuid from public.support_tickets where id=target_id)
    and hidden is distinct from (p_command->>'hidePost')::boolean;
   if found then
     insert into public.audit_log(actor,action,target) values(actor_id,case when (p_command->>'hidePost')::boolean then 'hide discussion' else 'restore discussion' end,target_id::text);
   end if;
 end if;
 elsif op='save' then
 if target_id is null then
 insert into public.premium_materials(kind,title,details,url,starts_at,published)
 values(p_command->>'kind',p_command->>'title',p_command->>'details',nullif(p_command->>'url',''),
 (p_command->>'starts_at')::timestamptz,(p_command->>'published')::boolean) returning id into target_id;
 else
 update public.premium_materials set kind=p_command->>'kind',title=p_command->>'title',
 details=p_command->>'details',url=nullif(p_command->>'url',''),starts_at=(p_command->>'starts_at')::timestamptz,
 published=(p_command->>'published')::boolean,updated_at=now() where id=target_id;
 if not found then raise exception 'Unknown entry'; end if;
 end if;
 if coalesce((p_command->>'bookable')::boolean,false) then
   if p_command->>'kind' not in ('Workshop','Training','Mentorship','Meetup') or p_command->>'starts_at' is null
      or coalesce((p_command->>'capacity')::int,0) not between 1 and 10000
      or coalesce((p_command->>'amount_paise')::int,-1) not between 0 and 100000000
      or (p_command->>'amount_paise')::int between 1 and 99
      or (p_command->>'kind'='Mentorship' and (p_command->>'capacity')::int<>1)
      then raise exception 'Invalid session'; end if;
   perform 1 from public.listings where id=target_id for update;
   if found and (exists(select 1 from public.bookings where listing_id=target_id and confirmed) or
      exists(select 1 from public.payments where listing_id=target_id and state='pending' and hold_until>now()))
      then raise exception 'Reserved session is locked'; end if;
   insert into public.listings(id,kind,title,description,starts_at,capacity,amount_paise,premium_only,published,host_id)
    values(target_id,case when p_command->>'kind'='Mentorship' then 'mentor' else lower(p_command->>'kind') end,
    p_command->>'title',p_command->>'details',(p_command->>'starts_at')::timestamptz,
    (p_command->>'capacity')::integer,(p_command->>'amount_paise')::integer,false,(p_command->>'published')::boolean,actor_id)
    on conflict(id) do update set kind=excluded.kind,title=excluded.title,description=excluded.description,
      starts_at=excluded.starts_at,capacity=excluded.capacity,amount_paise=excluded.amount_paise,
      published=excluded.published,updated_at=now();
 elsif exists(select 1 from public.listings where id=target_id) then
   raise exception 'Cannot detach session';
 end if;
 else raise exception 'Unknown operation'; end if;
 insert into public.audit_log(actor,action,target) values(actor_id,op,target_id::text);
 return '{"access":"admin","saved":true}';
end $$;
revoke all on function public.staff_console(text,text,boolean,jsonb) from public,anon,authenticated;
grant execute on function public.staff_console(text,text,boolean,jsonb) to service_role;
create function public.member_inbox(actor uuid,cmd jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 op text:=cmd->>'action'; topic text:=cmd->>'topic'; msg text:=trim(cmd->>'message');
 ref uuid:=(cmd->>'id')::uuid; n int:=greatest(0,coalesce((cmd->>'offset')::int,0));
 rows_json jsonb;
begin
 if op='mySupport' then
 select coalesce(jsonb_agg(to_jsonb(r)),'[]') into rows_json from (
 select id,left(id::text,8) as reference,payload->>'message' as message,payload->>'reply' as reply,
 coalesce(payload->>'status','Open') as status,revision,floor(extract(epoch from created_at)*1000)::bigint as created
 from public.support_tickets where user_id=actor order by created_at desc,id limit 26 offset n) r;
 return rows_json;
 end if;
 if op='thread' then
 if not exists(select 1 from public.support_tickets where id=ref and user_id=actor) then return '{"missing":true}'; end if;
 return jsonb_build_object('messages',public.ticket_page(ref,n));
 end if;
 if not exists(select 1 from public.subscriptions where user_id=actor and expires_at>now()) then return '{"denied":true}'; end if;
 if msg is not null then
 if length(msg) not between 1 and 1200 then return '{"invalid":true}'; end if;
 perform pg_advisory_xact_lock(hashtextextended(actor::text,0));
 end if;
 if op='flagPost' and msg is not null then
 if not exists(select 1 from public.discussions d where d.id=ref and d.user_id<>actor and not d.hidden) then return '{"missing":true}'; end if;
 if (select count(*) from public.support_tickets where user_id=actor and created_at>now()-interval '1 minute')>=5 then return '{"limited":true}'; end if;
 insert into public.support_tickets(user_id,payload) values(actor,jsonb_build_object('post',ref,'message','Community report · '||msg)) on conflict do nothing;
 return '{"received":true}';
 end if;
 if op in ('support','followUp') and msg is not null then
 if (select count(*) from public.support_tickets where user_id=actor and created_at>now()-interval '1 minute')>=5 then return '{"limited":true}'; end if;
 if op='support' then
 insert into public.support_tickets(user_id,payload) values(actor,jsonb_build_object('message',msg)) returning id into ref;
 else
 if (select count(*) from public.ticket_messages where ticket=ref and not staff and sent>now()-interval '1 minute')>=5 then return '{"limited":true}'; end if;
 update public.support_tickets set payload=payload||'{"status":"Open"}'::jsonb,revision=revision+1
 where id=ref and user_id=actor and revision=(cmd->>'revision')::int;
 if not found then return '{"conflict":true}'; end if;
 insert into public.ticket_messages(ticket,staff,body) values(ref,false,msg);
 end if;
 return jsonb_build_object('reference',left(ref::text,8));
 end if;
 if op='network' and topic in ('Careers','Projects','Mentor Q&A') then
 if ref is not null and not exists(select 1 from public.discussions d where d.id=ref and not d.hidden and d.payload->>'topic'=topic and d.payload->>'parent' is null)
 then return '{"missing":true}'; end if;
 if msg is not null then
 if length(msg)>500 then return '{"invalid":true}'; end if;
 if (select count(*) from public.discussions where user_id=actor and created_at>now()-interval '1 minute')>=10 then return '{"limited":true}'; end if;
 insert into public.discussions(user_id,payload) values(actor,jsonb_strip_nulls(jsonb_build_object('topic',topic,'parent',ref,'body',msg)));
 end if;
 select coalesce(jsonb_agg(to_jsonb(r)),'[]') into rows_json from (
 select d.id,d.payload->>'body' as body,(d.user_id=actor)::int as mine,d.created_at as created,
 (select count(*) from public.discussions child where not child.hidden and child.payload->>'parent'=d.id::text) as replies
 from public.discussions d where not d.hidden and d.payload->>'topic'=topic and coalesce(d.payload->>'parent','')=coalesce(ref::text,'')
 order by d.created_at desc,d.id limit 26 offset n) r;
 return rows_json;
 end if;
 return '{"invalid":true}';
end $$;
revoke all on function public.member_inbox(uuid,jsonb) from public,anon,authenticated;
grant execute on function public.member_inbox(uuid,jsonb) to service_role;
