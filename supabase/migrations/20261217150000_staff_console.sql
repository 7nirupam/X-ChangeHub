-- Private editorial drafts and published Premium materials.
create table public.premium_materials (
 id uuid primary key default gen_random_uuid(),
 kind text not null check(kind in ('Resource','Career path','Workshop','Meetup','Mentorship','Training','Announcement')),
 title text not null check(length(trim(title)) between 1 and 120),
 details text not null check(length(trim(details)) between 1 and 4000),
 url text check(url is null or (length(url)<=2048 and url ~ '^https://[^[:space:]]+$')),
 starts_at timestamptz,
 published boolean not null default false,
 updated_at timestamptz not null default now()
);
alter table public.premium_materials enable row level security;
revoke all on public.premium_materials from public,anon,authenticated;
grant select on public.premium_materials to service_role;
create index materials_by_visibility on public.premium_materials(published,updated_at desc);
-- Only the Edge Function can pass verified Firebase claims. Email alone cannot grant a role.
create function public.staff_console(p_uid text,p_email text,p_verified boolean,p_command jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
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
 'users',coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'name',p.display_name,'email',u.email,
 'expires',s.expires_at,'premium',coalesce(s.expires_at>now(),false)) order by p.display_name,p.id)
 from public.profiles p join auth.users u on u.id=p.id left join public.subscriptions s on p.id=s.user_id),'[]'),
 'tickets',coalesce((select jsonb_agg(jsonb_build_object('id',t.id,'name',p.display_name,'email',u.email,
 'message',t.payload->>'message','reply',t.payload->>'reply','status',coalesce(t.payload->>'status','Open'),
 'created',t.created_at) order by t.created_at desc)
 from public.support_tickets t join public.profiles p on t.user_id=p.id join auth.users u on p.id=u.id),'[]'),
 'materials',coalesce((select jsonb_agg(to_jsonb(m) order by m.updated_at desc) from public.premium_materials m),'[]'),
 'activity',coalesce((select jsonb_agg(to_jsonb(a) order by a.created_at desc) from
 (select action,target,created_at from public.audit_log order by created_at desc limit 50) a),'[]'));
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
 update public.support_tickets set payload=payload||jsonb_build_object('reply',msg,'status',status,'repliedAt',now())
 where id=target_id;
 if not found then raise exception 'Unknown ticket'; end if;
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
 else raise exception 'Unknown operation'; end if;
 insert into public.audit_log(actor,action,target) values(actor_id,op,target_id::text);
 return '{"access":"admin","saved":true}';
end $$;
revoke all on function public.staff_console(text,text,boolean,jsonb) from public,anon,authenticated;
grant execute on function public.staff_console(text,text,boolean,jsonb) to service_role;
