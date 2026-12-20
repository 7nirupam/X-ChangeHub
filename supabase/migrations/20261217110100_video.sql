-- The server authenticates the caller before passing a user id. No client RPC access.
create function public.reserve_video(p_user uuid, p_kind text, p_id uuid)
returns jsonb language plpgsql security invoker set search_path = '' as $$
declare
 d date; ts bigint; midnight bigint; room_key text; premium_end bigint;
 q public.study_time%rowtype; outstanding integer; remaining integer; ttl integer;
begin
 if p_kind='exchange' then
   select 'exchange:'||id||':'||requester_id||':'||teacher_id into room_key
   from public.skill_exchanges where id=p_id and p_user in (requester_id,teacher_id)
   and status in ('accepted','inProgress') for share;
 elsif p_kind='batch' then
   select 'batch:'||b.id||':'||b.teacher_id into room_key from public.batches b
   where b.id=p_id and b.active and (b.teacher_id=p_user or exists(
     select 1 from public.batch_members m where m.batch_id=b.id and m.user_id=p_user and m.confirmed))
   for share;
 end if;
 if room_key is null or exists(select 1 from public.bans where user_id=p_user) then
   return jsonb_build_object('status',403);
 end if;
 perform 1 from public.profiles where id=p_user for update;
 ts := floor(extract(epoch from clock_timestamp()));
 d := (to_timestamp(ts) at time zone 'Asia/Kolkata')::date;
 midnight := extract(epoch from ((d+1)::timestamp at time zone 'Asia/Kolkata'));
 insert into public.study_time(user_id,day) values (p_user,d) on conflict do nothing;
 select * into strict q from public.study_time where user_id=p_user and day=d for update;
 if ts-q.last_request<3 then return jsonb_build_object('status',429); end if;
 outstanding := greatest(0,q.reserved_until-ts);
 if outstanding>0 and q.room<>room_key then return jsonb_build_object('status',409); end if;
 select floor(extract(epoch from expires_at)) into premium_end from public.subscriptions where user_id=p_user;
 if premium_end>ts then
   ttl := least(120,premium_end-ts);
   update public.study_time set last_request=ts where user_id=p_user and day=d;
 else
   remaining := 900-q.used+outstanding;
   ttl := least(60,remaining,midnight-ts);
   if ttl<=0 then return jsonb_build_object('status',410); end if;
   update public.study_time set last_request=ts,room=room_key,reserved_until=ts+ttl,
     used=q.used+ttl-outstanding where user_id=p_user and day=d;
 end if;
 return jsonb_build_object('status',200,'room',room_key,'ttl',ttl,'remaining',remaining,
    'expires',ts+ttl,'quality',case when remaining is null then '720p' else '480p' end);
end $$;
revoke all on function public.reserve_video(uuid,text,uuid) from public,anon,authenticated;
grant execute on function public.reserve_video(uuid,text,uuid) to service_role;
