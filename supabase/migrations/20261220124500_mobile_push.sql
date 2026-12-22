-- Private device ownership and bounded, resumable delivery pages.
create table public.push_devices (
 id bigint generated always as identity primary key, uid text not null,
 token text unique not null check(length(token) between 32 and 4096),
 address text, touched timestamptz not null default now());
create index push_owner on public.push_devices(uid);
create index push_address on public.push_devices(address);
create table public.push_jobs (
 job text primary key, actor text not null, fingerprint text not null,
 created timestamptz not null default now(), accepted integer not null default 0,
 failed integer not null default 0, lease uuid, deadline timestamptz);
create index push_actor_time on public.push_jobs(actor,created);
create table public.push_targets (
 job text references public.push_jobs on delete cascade, device bigint not null, uid text not null,
 primary key(job,device));
alter table public.push_devices enable row level security;
alter table public.push_jobs enable row level security;
alter table public.push_targets enable row level security;
revoke all on public.push_devices,public.push_jobs,public.push_targets from public,anon,authenticated;
create function public.mobile_push(cmd jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare
 a text:=cmd->>'uid'; k text:=cmd->>'job'; op text:=cmd->>'op';
 j public.push_jobs%rowtype; page jsonb; nonce uuid;
begin
 if op='register' then
  perform pg_advisory_xact_lock(hashtextextended('push:'||a,0));
  insert into public.push_devices(uid,address,token) values(a,cmd->>'address',cmd->>'token')
  on conflict(token) do update set uid=excluded.uid,address=excluded.address,touched=now();
  delete from public.push_devices where id in (select id from public.push_devices where uid=a order by touched desc,id desc offset 5);
  return '{"registered":true}';
 end if;
 if op='claim' then
  perform pg_advisory_xact_lock(hashtextextended('push:'||a,0));
  select * into j from public.push_jobs where job=k for update;
  if not found then
   if (select count(*) from public.push_jobs where actor=a and created>now()-interval '1 minute')>=10 then return '{"limited":true}'; end if;
   delete from public.push_jobs where created<now()-interval '7 days';
   delete from public.push_devices where touched<now()-interval '45 days';
   insert into public.push_jobs(job,actor,fingerprint) values(k,a,cmd->>'fingerprint') returning * into j;
   insert into public.push_targets(job,device,uid)
   select k,d.id,d.uid from public.push_devices d where
    (cmd->>'audience'='all' or (cmd->>'audience'='exchange' and d.uid=cmd->>'target') or
     (cmd->>'audience'='emails' and d.address in (select jsonb_array_elements_text(cmd->'emails'))));
   if not found or (cmd->>'audience'='emails' and
     (select count(distinct address) from public.push_devices where address in (select jsonb_array_elements_text(cmd->'emails')))<>jsonb_array_length(cmd->'emails')) then
    if cmd->>'audience'<>'exchange' then delete from public.push_jobs where job=k;end if;
    return '{"empty":true}';
   end if;
  end if;
  if j.actor<>a or j.fingerprint<>cmd->>'fingerprint' then return '{"conflict":true}'; end if;
  if j.deadline>now() then return '{"busy":true}'; end if;
  delete from public.push_targets t where t.job=k and not exists(select 1 from public.push_devices d where d.id=t.device and d.uid=t.uid);
  select jsonb_agg(to_jsonb(r)) into page from (
   select d.id,d.uid,d.token from public.push_targets t join public.push_devices d on d.id=t.device and d.uid=t.uid
   where t.job=k order by t.device limit 40)r;
  if page is not null then
   nonce:=gen_random_uuid();
   update public.push_jobs set lease=nonce,deadline=now()+interval '60 seconds' where job=k;
   return jsonb_build_object('page',page,'lease',nonce);
  end if;
 elsif op='finish' then
  select * into j from public.push_jobs where job=k for update;
  if not found or j.actor<>a or j.lease is distinct from (cmd->>'lease')::uuid or j.lease is null then return '{"conflict":true}';end if;
  delete from public.push_devices d using public.push_targets t where t.job=k and d.id=t.device and d.uid=t.uid and d.id in (select value::bigint from jsonb_array_elements_text(cmd->'expired'));
  delete from public.push_targets where job=k and device in (select value::bigint from jsonb_array_elements_text(cmd->'done'));
  update public.push_jobs set lease=null,deadline=null,accepted=accepted+(cmd->>'accepted')::int,failed=failed+(cmd->>'failed')::int where job=k returning * into j;
 else raise exception 'Unsupported push action';
 end if;
 return jsonb_build_object('accepted',j.accepted,'failed',j.failed,'more',exists(select 1 from public.push_targets where job=k));
end $$;
revoke all on function public.mobile_push(jsonb) from public,anon,authenticated;
grant execute on function public.mobile_push(jsonb) to service_role;
