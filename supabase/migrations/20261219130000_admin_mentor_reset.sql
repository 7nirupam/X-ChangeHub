-- Only the staff function supplies identity claims. Check the current database role too.
create function public.reset_mentor_usage(p_uid text,p_email text,p_verified boolean,p_command jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 gate jsonb; admin_id uuid; recipient uuid; scope text:=p_command->>'scope';
begin
 gate:=public.staff_console(p_uid,p_email,p_verified,'{"action":"access"}'::jsonb);
 if gate->>'access' is distinct from 'admin' then return gate; end if;
 select s.user_id into strict admin_id from public.staff_roles s
 join public.identity_map m on m.user_id=s.user_id
 where m.firebase_uid=p_uid and s.role='admin' for share of s;
 if scope is null or scope not in ('session','both') or p_command->>'action' is distinct from 'resetTokens'
 then raise exception 'Invalid token reset'; end if;
 recipient:=(p_command->>'id')::uuid;
 if not exists(select 1 from public.profiles where id=recipient) then raise exception 'Unknown member';end if;
 -- Keep the current lease so a reply already in flight can still save. Settlement
 -- clamps refunds to zero and cannot add unused tokens to the refreshed allowance.
 insert into public.mentor_budget(member) values(recipient)
 on conflict(member) do update set spent=0,until_at=null,
 weekly=case when scope='both' then 0 else mentor_budget.weekly end,
 week_end=case when scope='both' then null else mentor_budget.week_end end;
 insert into public.audit_log(actor,action,target)
 values(admin_id,case when scope='both' then 'Reset AI session and week' else 'Reset AI session' end,recipient::text);
 return jsonb_build_object('access','admin','reset',scope,'id',recipient);
end $$;
revoke all on function public.reset_mentor_usage(text,text,boolean,jsonb) from public,anon,authenticated;
grant execute on function public.reset_mentor_usage(text,text,boolean,jsonb) to service_role;
