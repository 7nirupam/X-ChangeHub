-- Daily rewards use server time in India and a unique source per award.
create table public.learning_awards(
 member uuid references public.profiles on delete cascade,
 day date not null default (now() at time zone 'Asia/Kolkata')::date,
 source text not null, points int not null check(points between 1 and 25),
 primary key(member,day,source)
);
create table public.coach_progress(
 member uuid primary key references public.profiles on delete cascade,
 plan uuid references public.career_paths on delete cascade,
 stage int not null default 0 check(stage between 0 and 5),
 lesson jsonb, history jsonb not null default '[]', evidence jsonb not null default '[]',
 revision int not null default 0, calls int not null default 0, quota_day date,
 lease uuid, lease_end timestamptz
);
alter table public.learning_awards enable row level security;
alter table public.coach_progress enable row level security;
revoke all on public.learning_awards,public.coach_progress from public,anon,authenticated;
create function public.challenge_reward() returns trigger language plpgsql security definer set search_path='' as $$
begin
 insert into public.learning_awards(member,day,source,points)
 values(new.member,(new.earned_at at time zone 'Asia/Kolkata')::date,'challenge-'||new.challenge,25)
 on conflict do nothing;
 return new;
end $$;
revoke all on function public.challenge_reward() from public,anon,authenticated;
create trigger learning_win after insert on public.challenge_wins for each row execute function public.challenge_reward();
insert into public.learning_awards(member,day,source,points)
 select member,(earned_at at time zone 'Asia/Kolkata')::date,'challenge-'||challenge,25 from public.challenge_wins on conflict do nothing;
create function public.learning_day(actor uuid,activity text default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare d date:=(now() at time zone 'Asia/Kolkata')::date; earned int;
begin
 earned:=case activity when 'visit' then 1 when 'quiz' then 5 when 'exchange' then 15 when 'lesson' then 10 end;
 if earned is not null then
   insert into public.learning_awards(member,day,source,points) values(actor,d,activity,earned) on conflict do nothing;
 end if;
 return (with days as (select day,sum(points) pts from public.learning_awards where member=actor group by day),
 runs as (select day,day-(row_number() over(order by day))::int grp from days),
 spans as (select count(*) n,max(day) last_day from runs group by grp)
 select jsonb_build_object('date',d,'points',coalesce((select sum(pts) from days),0),
 'today',coalesce((select pts from days where day=d),0),
 'streak',coalesce((select max(n) from spans where last_day>=d-1),0),
 'best',coalesce((select max(n) from spans),0),
 'week',array(select exists(select 1 from days where day=d-i) from generate_series(6,0,-1) i),
 'done',array(select source from public.learning_awards where member=actor and day=d)));
end $$;
revoke all on function public.learning_day(uuid,text) from public,anon,authenticated;
grant execute on function public.learning_day(uuid,text) to service_role;
create function public.coach_session(actor uuid,cmd jsonb) returns jsonb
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
   if p.calls>=15 or (p.lease is not null and p.lease_end>now()) then return '{"limited":true}';end if;
   if cmd->>'kind'='lesson' and (p.lesson is not null or p.stage>=5) then return '{"stale":true}';end if;
   if cmd->>'kind'='review' and (p.lesson is null or p.lesson->>'passed' is distinct from 'true') then return '{"stale":true}';end if;
   p.lease:=gen_random_uuid();p.lease_end:=now()+interval '55 seconds';p.calls:=p.calls+1;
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
 return jsonb_build_object('revision',p.revision,'stage',p.stage,'history',p.history,'progress',p.evidence,'remaining',15-p.calls,
 'lesson',case when p.lesson is null then null else p.lesson||jsonb_build_object('quiz',
 (select jsonb_agg(item-'answer'-'why' order by i) from jsonb_array_elements(p.lesson->'quiz') with ordinality q(item,i))) end);
end $$;
revoke all on function public.coach_session(uuid,jsonb) from public,anon,authenticated;
grant execute on function public.coach_session(uuid,jsonb) to service_role;
