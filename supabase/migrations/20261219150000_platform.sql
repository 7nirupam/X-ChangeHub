-- Default policy preserves existing member allowances. Zero disables the optional platform cap.
create table public.ops_policy(
 singleton boolean primary key default true check(singleton),
 ai boolean not null default true, checkout boolean not null default true,
 daily_limit integer not null default 0 check(daily_limit between 0 and 1000000000),
 free_day int not null default 1000 check(free_day between 1 and 1000000),
 paid_session int not null default 1000 check(paid_session between 1 and 1000000),
 free_week int not null default 5000 check(free_week between 1 and 1000000),
 paid_week int not null default 9000 check(paid_week between 1 and 1000000),
 spend_cents int not null default 0 check(spend_cents between 0 and 1000000000),
 revision int not null default 1);
alter table public.mentor_budget drop constraint mentor_budget_spent_check,drop constraint mentor_budget_weekly_check;
alter table public.mentor_budget add check(spent between 0 and 1000000),add check(weekly between 0 and 1000000);
insert into public.ops_policy default values;
create table public.ops_usage(
 day date primary key, charged bigint not null default 0 check(charged>=0),
 free_tokens bigint not null default 0, paid_tokens bigint not null default 0,
 chats int not null default 0, lessons int not null default 0, reviews int not null default 0,
 inputs bigint not null default 0, resets int not null default 0);
alter table public.mentor_budget add column reservation_day date;
create table public.ops_incident(
 id uuid primary key default gen_random_uuid(),service text not null,
 started timestamptz not null default now(),last_seen timestamptz not null default now(),
 hits int not null default 1, acknowledged timestamptz, resolved timestamptz);
create unique index ops_one_open on public.ops_incident(service) where resolved is null;
create table public.ops_calls(
 bucket timestamptz primary key, attempts bigint default 1,joined bigint,join_ms bigint,
 samples bigint,loss bigint,delay bigint,rejoins bigint,seconds bigint);
create table public.ops_call_guard(member uuid primary key references auth.users on delete cascade,last_at timestamptz not null);
alter table public.ops_policy enable row level security;
alter table public.ops_usage enable row level security;
alter table public.ops_calls enable row level security;
alter table public.ops_call_guard enable row level security;
alter table public.ops_incident enable row level security;
revoke all on public.ops_policy,public.ops_usage,public.ops_incident,public.ops_calls,public.ops_call_guard from public,anon,authenticated,service_role;
create function public.ops_signal(label text) returns void language sql set search_path='' as $$
 insert into public.ops_incident as i(service) values(label)
 on conflict(service) where resolved is null do update set last_seen=now(),hits=i.hits+1;
$$;
revoke all on function public.ops_signal(text) from public,anon,authenticated,service_role;
create function public.ops_watch() returns trigger language plpgsql security definer set search_path='' as $$
declare failures int; volume int;
begin
 if new.errors=0 or (tg_op='UPDATE' and old.errors=new.errors) then return new;end if;
 select sum(errors),sum(requests) into failures,volume from public.ops_minute
 where service=new.service and bucket>=date_trunc('minute',now())-interval '4 minutes';
 if new.service='Payment webhook' or (failures>=3 and failures*20>volume) then perform public.ops_signal(new.service);end if;
 return new;
end $$;
create trigger ops_error after insert or update on public.ops_minute for each row execute function public.ops_watch();
create function public.ops_call(actor uuid,stats jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare
 good int:=(stats->>'joined')::boolean::int;
 sampled int:=(stats->>'sampled')::boolean::int;
 failures bigint; volume bigint;
begin
 insert into public.ops_call_guard as g values(actor,now())
 on conflict(member) do update set last_at=now() where g.last_at<=now()-interval '30 seconds';
 if not found then return '{"limited":true}';end if;
 insert into public.ops_calls as c(bucket,joined,join_ms,samples,loss,delay,rejoins,seconds)
 values(date_trunc('minute',now()),good,good*(stats->>'joinMs')::int,sampled,sampled*(stats->>'loss')::int,
 sampled*(stats->>'delay')::int,(stats->>'rejoins')::int,(stats->>'seconds')::int)
 on conflict(bucket) do update set attempts=c.attempts+1,joined=c.joined+excluded.joined,
 join_ms=c.join_ms+excluded.join_ms,samples=c.samples+excluded.samples,loss=c.loss+excluded.loss,
 delay=c.delay+excluded.delay,rejoins=c.rejoins+excluded.rejoins,seconds=c.seconds+excluded.seconds;
 delete from public.ops_calls where bucket<now()-interval '24 hours';
 delete from public.ops_call_guard where last_at<now()-interval '1 day';
 if good=0 then
 select sum(attempts-joined),sum(attempts) into failures,volume from public.ops_calls where bucket>=now()-interval '15 minutes';
 if volume>=20 and failures*10>volume then perform public.ops_signal('Video join reports');end if;
 end if;
 return '{"ok":true}';
end $$;
create index ops_guard_time on public.ops_call_guard(last_at);
create function public.ops_checkout() returns boolean language sql security definer set search_path='' as $$
 select checkout from public.ops_policy where singleton;
$$;
create function public.ops_reset_count() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.ops_usage as u(day,resets) values((now() at time zone 'Asia/Kolkata')::date,1)
 on conflict(day) do update set resets=u.resets+1;
 return new;
end $$;
create trigger ops_reset after insert on public.audit_log for each row when(new.action in ('Reset AI session','Reset AI session and week')) execute function public.ops_reset_count();
create function public.ops_control(p_uid text,p_email text,p_verified boolean,p_command jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 gate jsonb:=public.staff_console(p_uid,p_email,p_verified,'{"action":"access"}');
 admin_id uuid; op text:=p_command->>'action'; target text:=p_command->>'target'; policy public.ops_policy;
 span int:=case when p_command->>'minutes'='1440' then 1440 else 15 end;
 today date:=(now() at time zone 'Asia/Kolkata')::date;
begin
 if gate->>'access' is distinct from 'admin' then return gate; end if;
 select s.user_id into strict admin_id from public.staff_roles s join public.identity_map m on m.user_id=s.user_id
 where s.role='admin' and m.firebase_uid=p_uid for share of s;
 if op='policy' then
   select * into policy from public.ops_policy where singleton for update;
   if policy.revision is distinct from (p_command->>'revision')::int then return '{"access":"admin","conflict":true}';end if;
   if target='ai' then policy.ai:=(p_command->>'enabled')::boolean;
   elsif target='checkout' then policy.checkout:=(p_command->>'enabled')::boolean;
   elsif target='dailyLimit' then policy.daily_limit:=(p_command->>'limit')::int;
   elsif target='free_day' then policy.free_day:=(p_command->>'limit')::int;
   elsif target='paid_session' then policy.paid_session:=(p_command->>'limit')::int;
   elsif target='free_week' then policy.free_week:=(p_command->>'limit')::int;
   elsif target='paid_week' then policy.paid_week:=(p_command->>'limit')::int;
   elsif target='spend_cents' then policy.spend_cents:=(p_command->>'limit')::int;
   else raise exception 'Invalid policy';end if;
   update public.ops_policy set ai=policy.ai,checkout=policy.checkout,daily_limit=policy.daily_limit,
    free_day=policy.free_day,free_week=policy.free_week,paid_session=policy.paid_session,
    paid_week=policy.paid_week,spend_cents=policy.spend_cents,revision=revision+1 where singleton;
   insert into public.audit_log(actor,action,target) values(admin_id,'Change operations policy',target||' '||case when target in ('ai','checkout') then p_command->>'enabled' else p_command->>'limit' end);
 elsif op in ('acknowledge','resolve') then
   update public.ops_incident set acknowledged=coalesce(acknowledged,now()),resolved=case when op='resolve' then now() end
   where id=target::uuid and resolved is null and (op='resolve' or acknowledged is null);
   if not found then return '{"access":"admin","conflict":true}';end if;
   insert into public.audit_log(actor,action,target) values(admin_id,op||' incident',target);
 elsif op<>'operations' then raise exception 'Invalid action';end if;
 return public.ops_summary(p_uid,p_email,p_verified,p_command)||jsonb_build_object(
 'policy',(select to_jsonb(p)-'singleton' from public.ops_policy p),
 'day',today,'usage',coalesce((select to_jsonb(u) from public.ops_usage u where day=today),'{}'),
 'week',(select coalesce(jsonb_agg(to_jsonb(u) order by day desc),'[]') from public.ops_usage u where day>=today-6),
 'incidents',(select coalesce(jsonb_agg(to_jsonb(i) order by resolved nulls first,last_seen desc),'[]') from
 (select * from public.ops_incident order by (resolved is null) desc,last_seen desc limit 20)i),
 'calls',(select jsonb_build_object('attempts',sum(attempts),'joined',sum(joined),'rejoins',sum(rejoins),
 'joinMs',round(sum(join_ms)/nullif(sum(joined),0)),'loss',round(sum(loss)/nullif(sum(samples),0),1),
 'delay',round(sum(delay)/nullif(sum(samples),0)),'seconds',sum(seconds))
 from public.ops_calls where bucket>=date_trunc('minute',now())-make_interval(mins=>span-1)));
end $$;
revoke all on function public.ops_call(uuid,jsonb),public.ops_checkout(),public.ops_control(text,text,boolean,jsonb),public.ops_watch(),public.ops_reset_count() from public,anon,authenticated;
grant execute on function public.ops_call(uuid,jsonb),public.ops_checkout(),public.ops_control(text,text,boolean,jsonb) to service_role;
create or replace function public.coach_session(actor uuid,cmd jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
 current_day date:=(now() at time zone 'Asia/Kolkata')::date;
 policy public.ops_policy; total bigint; actual int;
 q public.mentor_budget; op text:=cmd->>'op'; k text:=cmd->>'kind';
 paid boolean; allowance int; input_count bigint; ceiling int; available int; refund int;
 r jsonb; t timestamptz:=now();
begin
 insert into public.mentor_budget(member) values(actor) on conflict do nothing;
 select * into q from public.mentor_budget where member=actor for update;
 select exists(select 1 from public.subscriptions where user_id=actor and expires_at>t) into paid;
 select * into strict policy from public.ops_policy where singleton;
 allowance:=case when paid then policy.paid_session else policy.free_day end;
 ceiling:=case when paid then policy.paid_week else policy.free_week end;
 if op in ('save','cancel') then
   if q.ticket is null or q.ticket is distinct from (cmd->>'lease')::uuid or q.expires<=t
      or q.premium<>paid or (op='save' and k is distinct from q.action) then return '{"stale":true}';end if;
   refund:=q.reserved-greatest(0,least(q.reserved,coalesce((cmd->>'used')::int,q.reserved)));
   if q.reservation_day is not null then
     actual:=q.reserved-refund;
     update public.ops_usage set charged=charged-refund,
      free_tokens=free_tokens+case when paid then 0 else actual end,
      paid_tokens=paid_tokens+case when paid then actual else 0 end,
      chats=chats+(q.action='chat' and op='save')::int,
      lessons=lessons+(q.action='lesson' and op='save')::int,
      reviews=reviews+(q.action='review' and op='save')::int,
      inputs=inputs+least(1000000,greatest(0,(cmd->>'inputTokens')::int))
      where day=q.reservation_day;
   end if;
   q.spent:=greatest(0,q.spent-refund);q.weekly:=greatest(0,q.weekly-refund);q.ticket:=null;
 elsif q.expires<=t then q.ticket:=null;
 end if;
 if q.week_end<=t then q.week_end:=null;q.weekly:=0;end if;
 if q.until_at<=t or q.premium is distinct from paid then q.until_at:=null;q.spent:=0;end if;
 if q.ticket is not null and q.premium is distinct from paid then return '{"limited":true}';end if;
 available:=greatest(0,least(allowance-q.spent,ceiling-q.weekly));
 if op='begin' then
   if not paid and k is distinct from 'chat' then return '{"denied":true}';end if;
   if q.ticket is not null or available=0 then return '{"limited":true}';end if;
   perform 1 from public.ops_policy where singleton and revision=policy.revision for share;
   if not found then return '{"stale":true}'; end if;
   if not policy.ai then return '{"paused":true}';end if;
   insert into public.ops_usage(day) values(current_day) on conflict do nothing;
   select charged,inputs into total,input_count from public.ops_usage where day=current_day for update;
   -- Rates in hundredths of a USD per million tokens. In-flight output is reserved.
   -- This cutoff is an estimate because prompt usage arrives after generation.
   if policy.spend_cents>0 and input_count*14+total*40>=policy.spend_cents::bigint*1000000 then
     perform public.ops_signal('AI daily estimated spend');
     return '{"paused":true}';
   end if;
   if policy.daily_limit>0 then
     available:=least(available,policy.daily_limit-total);
     if available<=0 then
       perform public.ops_signal('AI daily output cap');
       return '{"limited":true}';
     end if;
   end if;
   q.reservation_day:=current_day;
   q.reserved:=least(available,case k when 'lesson' then 1000 when 'review' then 350 else 400 end);
   q.action:=k;q.expires:=t+interval '55 seconds';
   q.week_end:=coalesce(q.week_end,t+interval '7 days');
   q.until_at:=coalesce(q.until_at,case when paid then t+interval '8 hours' else
     ((t at time zone 'Asia/Kolkata')::date+1)::timestamp at time zone 'Asia/Kolkata' end);
   q.spent:=q.spent+q.reserved;q.weekly:=q.weekly+q.reserved;
 end if;
 if paid then
   r:=public.coach_course(actor,cmd);
   if op='begin' and not (r?'lease') then return r;end if;
 else
   if op='grade' then return '{"denied":true}';end if;
   if op='save' then
     q.history:=q.history||jsonb_build_array(jsonb_build_object('ask',cmd->>'text','answer',cmd->'output'->>'answer'));
     if jsonb_array_length(q.history)>6 then q.history:=q.history-0;end if;
   end if;
   r:=jsonb_build_object('stage',0,'history',q.history);
   if op='begin' then r:=r||jsonb_build_object('lease',gen_random_uuid());end if;
 end if;
 if op='begin' then
   q.ticket:=(r->>'lease')::uuid;
   update public.ops_usage set charged=charged+q.reserved where day=current_day;
 end if;
 update public.mentor_budget set reservation_day=q.reservation_day,premium=paid,until_at=q.until_at,week_end=q.week_end,spent=q.spent,
 weekly=q.weekly,ticket=q.ticket,expires=q.expires,reserved=q.reserved,action=q.action,history=q.history where member=actor;
 if op='begin' then return r||jsonb_build_object('budget',q.reserved);end if;
 select u.charged,u.inputs into total,input_count from public.ops_usage u where day=current_day;
 total:=coalesce(total,0);
 input_count:=coalesce(input_count,0);
 return r||jsonb_build_object('freeChat',not paid,'remaining',greatest(0,least(allowance-q.spent,ceiling-q.weekly)),
 'sessionLimit',allowance,'sessionLeft',greatest(0,allowance-q.spent),'weekLeft',greatest(0,ceiling-q.weekly),'weekLimit',ceiling,
 'aiEnabled',policy.ai and (policy.daily_limit=0 or total<policy.daily_limit)
  and (policy.spend_cents=0 or input_count*14+total*40<policy.spend_cents::bigint*1000000),
 'sessionReset',q.until_at,'weekReset',q.week_end);
end $$;
create or replace function public.ops_record(metric jsonb) returns jsonb
language plpgsql security definer set search_path='' set lock_timeout='250ms' as $$
declare
 stamp timestamptz:=date_trunc('minute',now());
 code int:=(metric->>'status')::int;
 ms int:=(metric->>'ms')::int;
 n int:=coalesce((metric->>'count')::int,1);
 total_ms int:=coalesce((metric->>'totalMs')::int,ms);
 label text:=metric->>'service';
begin
 if n not between 1 and 100 or total_ms not between ms and ms*n or label not in ('Learning','AI generation','Video access','Payments','Support','Profile','Admin','Payment webhook')
 or code not between 100 and 599 or ms not between 0 and 600000 then raise exception 'Invalid metric';end if;
 insert into public.ops_minute as m(bucket,service,requests,errors,limited,rejected,elapsed,slowest,inputs,outputs)
 values(stamp,label,n,n*(code>=500)::int,n*(code=429)::int,n*(code between 400 and 499 and code<>429)::int,
 total_ms,ms,greatest(0,(metric->>'input')::int),greatest(0,(metric->>'output')::int))
 on conflict(bucket,service) do update set requests=m.requests+excluded.requests,errors=m.errors+excluded.errors,
 limited=m.limited+excluded.limited,rejected=m.rejected+excluded.rejected,elapsed=m.elapsed+excluded.elapsed,
 slowest=greatest(m.slowest,excluded.slowest),inputs=m.inputs+excluded.inputs,outputs=m.outputs+excluded.outputs;
 if exists(select 1 from public.ops_minute where bucket<stamp-interval '24 hours' limit 1) then
 delete from public.ops_minute where bucket<stamp-interval '24 hours';
 end if;
return '{}'::jsonb;
end $$;
