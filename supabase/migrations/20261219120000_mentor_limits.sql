create function public.coach_course(actor uuid,cmd jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
 d date:=(now() at time zone 'Asia/Kolkata')::date;
 p public.coach_progress; path public.career_paths;
 op text:=cmd->>'op'; result jsonb; correct int; feedback jsonb;
begin
 if not exists(select 1 from public.subscriptions where user_id=actor and expires_at>now()) then return '{"denied":true}'; end if;
 select * into path from public.career_paths where user_id=actor order by created_at desc,id desc limit 1;
 if not found then return '{"needsPlan":true}';end if;
 insert into public.coach_progress(member,plan) values(actor,path.id) on conflict do nothing;
 select * into p from public.coach_progress where member=actor for update;
 if p.plan<>path.id then
   if p.lesson is distinct from null or p.stage>0 or p.history<>'[]'::jsonb then
     if (select payload->'profile'->>'goal' from public.career_paths where id=p.plan) is distinct from path.payload->'profile'->>'goal' then
       p.stage:=0; p.evidence:='[]'; p.history:='[]';
     end if;
   end if;
   p.plan:=path.id;p.lesson:=null;p.lease:=null;p.revision:=p.revision+1;
 end if;
 if p.quota_day is distinct from d then p.calls:=0;p.quota_day:=d;end if;
 if op='begin' then
   if (p.lease is not null and p.lease_end>now()) then return '{"limited":true}';end if;
   if cmd->>'kind'='lesson' and (p.lesson is not null or p.stage>=5) then return '{"stale":true}';end if;
   if cmd->>'kind'='review' and (p.lesson is null or p.lesson->>'passed' is distinct from 'true') then return '{"stale":true}';end if;
   p.lease:=gen_random_uuid();p.lease_end:=now()+interval '55 seconds';
   result:=jsonb_build_object('lease',p.lease,'profile',path.payload->'profile','study',path.payload->'result',
     'stage',p.stage,'history',p.history,'progress',p.evidence,'lesson',p.lesson-'quiz');
 elsif op in ('save','cancel') then
   if p.lease is null or p.lease is distinct from (cmd->>'lease')::uuid then return '{"stale":true}';end if;
   p.lease:=null;
   if op='save' then
     if cmd->>'kind'='lesson' then p.lesson:=cmd->'output';
     elsif cmd->>'kind'='review' then
       feedback:=cmd->'output';
       p.evidence:=p.evidence||jsonb_build_array(jsonb_build_object('stage',p.stage,'work',cmd->>'text','score',p.lesson->'score','review',feedback));
       if jsonb_array_length(p.evidence)>12 then p.evidence:=p.evidence-0;end if;
       if (feedback->>'pass')::boolean then
         perform public.learning_day(actor,'lesson');p.stage:=p.stage+1;p.lesson:=null;
       end if;
     else
       p.history:=p.history||jsonb_build_array(jsonb_build_object('ask',cmd->>'text','answer',cmd->'output'->>'answer'));
       if jsonb_array_length(p.history)>8 then p.history:=p.history-0;end if;
     end if;
     p.revision:=p.revision+1;
   end if;
 elsif op='grade' then
   if p.lesson is null or p.revision is distinct from (cmd->>'revision')::int or p.lesson->>'passed'='true' then return '{"stale":true}';end if;
   select count(*) filter(where (item->>'answer')::int=(cmd->'answers'->>(i::int-1))::int),
     jsonb_agg(jsonb_build_object('correct',(item->>'answer')::int=(cmd->'answers'->>(i::int-1))::int,
     'why',item->>'why') order by i) into correct,feedback from jsonb_array_elements(p.lesson->'quiz') with ordinality q(item,i);
   p.lesson:=p.lesson||jsonb_build_object('score',correct,'passed',correct>=2,'feedback',feedback);
   p.revision:=p.revision+1;
 end if;
 update public.coach_progress set plan=p.plan,lesson=p.lesson,stage=p.stage,revision=p.revision,
 history=p.history,evidence=p.evidence,calls=p.calls,quota_day=d,lease=p.lease,lease_end=p.lease_end where member=actor;
 if op='begin' then return result;end if;
 return jsonb_build_object('revision',p.revision,'stage',p.stage,'history',p.history,'progress',p.evidence,'remaining',0,
 'lesson',case when p.lesson is null then null else p.lesson||jsonb_build_object('quiz',
 (select jsonb_agg(item-'answer'-'why' order by i) from jsonb_array_elements(p.lesson->'quiz') with ordinality q(item,i))) end);
end $$;
revoke all on function public.coach_course(uuid,jsonb) from public,anon,authenticated,service_role;
create table public.mentor_budget(
 member uuid primary key references auth.users(id) on delete cascade,
 premium boolean, until_at timestamptz, week_end timestamptz,
 spent integer not null default 0 check(spent between 0 and 1000), weekly integer not null default 0 check(weekly between 0 and 9000),
 ticket uuid, expires timestamptz, reserved integer, action text,
 history jsonb not null default '[]'
);
alter table public.mentor_budget enable row level security;
revoke all on public.mentor_budget from public,anon,authenticated,service_role;
create or replace function public.coach_session(actor uuid,cmd jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
 q public.mentor_budget; op text:=cmd->>'op'; k text:=cmd->>'kind';
 paid boolean; ceiling int; available int; refund int;
 r jsonb; t timestamptz:=now();
begin
 insert into public.mentor_budget(member) values(actor) on conflict do nothing;
 select * into q from public.mentor_budget where member=actor for update;
 select exists(select 1 from public.subscriptions where user_id=actor and expires_at>t) into paid;
 ceiling:=case when paid then 9000 else 5000 end;
 if op in ('save','cancel') then
   if q.ticket is null or q.ticket is distinct from (cmd->>'lease')::uuid or q.expires<=t
      or q.premium<>paid or (op='save' and k is distinct from q.action) then return '{"stale":true}';end if;
   refund:=q.reserved-greatest(0,least(q.reserved,coalesce((cmd->>'used')::int,q.reserved)));
   q.spent:=greatest(0,q.spent-refund);q.weekly:=greatest(0,q.weekly-refund);q.ticket:=null;
 elsif q.expires<=t then q.ticket:=null;
 end if;
 if q.week_end<=t then q.week_end:=null;q.weekly:=0;end if;
 if q.until_at<=t or q.premium is distinct from paid then q.until_at:=null;q.spent:=0;end if;
 if q.ticket is not null and q.premium is distinct from paid then return '{"limited":true}';end if;
 available:=greatest(0,least(1000-q.spent,ceiling-q.weekly));
 if op='begin' then
   if not paid and k is distinct from 'chat' then return '{"denied":true}';end if;
   if q.ticket is not null or available=0 then return '{"limited":true}';end if;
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
 if op='begin' then q.ticket:=(r->>'lease')::uuid;end if;
 update public.mentor_budget set premium=paid,until_at=q.until_at,week_end=q.week_end,spent=q.spent,
 weekly=q.weekly,ticket=q.ticket,expires=q.expires,reserved=q.reserved,action=q.action,history=q.history where member=actor;
 if op='begin' then return r||jsonb_build_object('budget',q.reserved);end if;
 return r||jsonb_build_object('freeChat',not paid,'remaining',greatest(0,least(1000-q.spent,ceiling-q.weekly)),
 'sessionLeft',1000-q.spent,'weekLeft',greatest(0,ceiling-q.weekly),'weekLimit',ceiling,
 'sessionReset',q.until_at,'weekReset',q.week_end);
end $$;
