create table public.call_presence(
 room text, member uuid references public.profiles on delete cascade, session_id uuid not null,
 rtc_id bigint not null, consent boolean not null, valid_until timestamptz not null,
 primary key(room,member)
);
create table public.call_reports(
 id uuid primary key default gen_random_uuid(), reporter uuid not null references public.profiles,
 subject uuid not null references public.profiles, room text not null, session_id uuid not null,
 reason text not null check(reason in ('Abusive language','Fraud or scam','Harassment','Other')),
 details text not null check(length(details)<=1200), clip bytea check(octet_length(clip) between 2 and 96000 and octet_length(clip)%2=0),
 created_at timestamptz not null default now(), decided_at timestamptz, days int check(days in(0,1,5,7)), decision text,
 unique(reporter,session_id),check(reporter<>subject)
);
create index reports_subject on public.call_reports(subject,created_at);
create table public.study_challenges(
 id uuid primary key default gen_random_uuid(), title text not null check(length(trim(title)) between 1 and 120),
 topic text not null check(length(trim(topic)) between 1 and 60), prompt text not null check(length(trim(prompt)) between 1 and 1500),
 choices text[] not null check(cardinality(choices)=4), solution int not null check(solution between 0 and 3),
 explanation text not null check(length(trim(explanation)) between 1 and 1500),
 published boolean not null default false, created_at timestamptz not null default now()
);
create table public.challenge_wins(
 member uuid references public.profiles on delete cascade, challenge uuid references public.study_challenges,
 earned_at timestamptz not null default now(), primary key(member,challenge)
);
do $$ declare t text; begin
 foreach t in array array['call_presence','call_reports','study_challenges','challenge_wins'] loop
 execute format('alter table public.%I enable row level security',t);
 execute format('revoke all on public.%I from public,anon,authenticated',t);
 execute format('grant select,insert,update,delete on public.%I to service_role',t);
 end loop;
end $$;
create function public.study_tools(member_id uuid,cmd jsonb)
returns jsonb language plpgsql security invoker set search_path='' as $$
declare op text:=cmd->>'action'; me public.call_presence; peer public.call_presence; q public.study_challenges;
 evidence bytea; rid uuid; n int; suspended timestamptz;
begin
 select max(decided_at+days*interval '1 day') into suspended from public.call_reports where subject=member_id and days>0;
 if op='status' then return jsonb_build_object('until',case when suspended>now() then suspended end); end if;
 if suspended>now() then return '{"blocked":true}';end if;
 if op='presence' then
 insert into public.call_presence as p(room,member,session_id,rtc_id,consent,valid_until)
 values(cmd->>'room',member_id,(cmd->>'session')::uuid,(cmd->>'rtc')::bigint,(cmd->>'consent')::boolean,to_timestamp((cmd->>'expires')::bigint))
 on conflict(room,member) do update set session_id=excluded.session_id,rtc_id=excluded.rtc_id,consent=excluded.consent,valid_until=excluded.valid_until;
 return '{}';
 elsif op in ('peer','report','depart') then
 select * into me from public.call_presence where member=member_id and room=cmd->>'room' and session_id=(cmd->>'session')::uuid;
 if not found then return '{"missing":true}';end if;
 if op='depart' then
 update public.call_presence set valid_until=least(now(),valid_until) where room=me.room and member=member_id;
 return '{}';end if;
 select * into peer from public.call_presence where room=me.room and member<>member_id and rtc_id=(cmd->>'rtc')::bigint;
 if not found or peer.valid_until<now()-interval '5 minutes' or me.valid_until<now()-interval '5 minutes' then return '{"missing":true}';end if;
 if op='peer' then return jsonb_build_object('both',peer.consent and me.consent and least(peer.valid_until,me.valid_until)>now(),'peer',peer.session_id); end if;
 if length(cmd->>'audio')>0 then
 if not (me.consent and peer.consent) or (cmd->>'peer')::uuid is distinct from peer.session_id then return '{"retryWithoutAudio":true}';end if;
 evidence:=decode(cmd->>'audio','base64');end if;
 insert into public.call_reports(reporter,subject,session_id,room,reason,details,clip)
 values(member_id,peer.member,me.session_id,me.room,cmd->>'reason',coalesce(cmd->>'details',''),evidence)
 on conflict(reporter,session_id) do nothing returning id into rid;
 if rid is null then select id into rid from public.call_reports where reporter=member_id and session_id=me.session_id;end if;
 return jsonb_build_object('reference',rid);
 elsif op='challenges' then
 return jsonb_build_object('points',(select count(*)*25 from public.challenge_wins where member=member_id),
 'items',coalesce((select jsonb_agg(jsonb_build_object('id',c.id,'topic',c.topic,'title',c.title,'prompt',c.prompt,'choices',c.choices,'won',w.member is not null,'explanation',case when w.member is not null then c.explanation end) order by c.created_at desc)
 from public.study_challenges c left join public.challenge_wins w on w.challenge=c.id and w.member=member_id where c.published),'[]'));
 elsif op='attempt' then
 select * into q from public.study_challenges where id=(cmd->>'id')::uuid and published;
 if not found then return '{"missing":true}';end if;
 if q.solution is distinct from (cmd->>'choice')::int then return '{"correct":false}';end if;
 insert into public.challenge_wins(member,challenge) values(member_id,q.id) on conflict do nothing;
 get diagnostics n=row_count;
 return jsonb_build_object('correct',true,'points',25*n,'explanation',q.explanation);
 end if;
 raise exception 'Invalid action';
end $$;
revoke all on function public.study_tools(uuid,jsonb) from public,anon,authenticated;
grant execute on function public.study_tools(uuid,jsonb) to service_role;
create function public.review_tools(actor_id uuid,cmd jsonb)
returns jsonb language plpgsql security invoker set search_path='' as $$
declare op text:=cmd->>'action'; rid uuid:=(cmd->>'id')::uuid; clip_data text;
begin
 if not exists(select 1 from public.staff_roles where user_id=actor_id and role='admin') then raise exception 'Denied';end if;
 if op='cases' then
 return jsonb_build_object('access','admin','cases',coalesce((select jsonb_agg(jsonb_build_object(
 'id',r.id,'subject',r.subject,'name',p.display_name,'created',r.created_at,'reason',r.reason,'details',r.details,'days',r.days,'decision',r.decision,
 'hasClip',r.clip is not null and r.created_at>now()-interval '7 days','joined',p.created_at,
 'prior',(select count(*) from public.call_reports t where t.subject=r.subject and t.created_at<r.created_at),
 'confirmed',(select count(*) from public.call_reports t where t.subject=r.subject and t.id<>r.id and t.days>0))
 order by r.decided_at nulls first,r.created_at desc) from public.call_reports r join public.profiles p on r.subject=p.id),'[]'),
 'challenges',coalesce((select jsonb_agg(to_jsonb(c) order by created_at desc) from public.study_challenges c),'[]'));
 elsif op='clip' then
 select encode(clip,'base64') into clip_data from public.call_reports where id=rid and created_at>now()-interval '7 days' and decided_at is null;
 if clip_data is null then raise exception 'Unavailable';end if;
 elsif op='decide' then
 if (cmd->>'days')::int not in (0,1,5,7) or cmd->>'days' is null or coalesce(length(trim(cmd->>'decision')),0) not between 3 and 600 then raise exception 'Decision required';end if;
 update public.call_reports set days=(cmd->>'days')::int,decision=cmd->>'decision',decided_at=now(),clip=null where id=rid and decided_at is null;
 if not found then raise exception 'Already reviewed';end if;
 elsif op='challenge' then
 if exists(select 1 from jsonb_array_elements_text(cmd->'choices') v where v is null or length(trim(v)) not between 1 and 250) then raise exception 'Invalid option';end if;
 insert into public.study_challenges(title,topic,prompt,choices,solution,explanation)
 values(cmd->>'title',cmd->>'topic',cmd->>'prompt',array(select jsonb_array_elements_text(cmd->'choices')),(cmd->>'solution')::int,cmd->>'explanation') returning id into rid;
 elsif op='publishChallenge' then
 update public.study_challenges set published=(cmd->>'published')::boolean where id=rid;
 if not found then raise exception 'Not found';end if;
 else raise exception 'Invalid action';end if;
 insert into public.audit_log(actor,action,target) values(actor_id,op,rid::text);
 return jsonb_build_object('access','admin','id',rid,'audio',replace(clip_data,E'\n',''));
end $$;
revoke all on function public.review_tools(uuid,jsonb) from public,anon,authenticated;
grant execute on function public.review_tools(uuid,jsonb) to service_role;
