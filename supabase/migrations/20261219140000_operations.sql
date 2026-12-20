create table public.ops_minute (
 bucket timestamptz not null, service text not null,
 requests bigint not null default 1, errors bigint not null, limited bigint not null,
 rejected bigint not null, elapsed bigint not null, slowest int not null,
 inputs bigint not null, outputs bigint not null, primary key(bucket,service)
);
alter table public.ops_minute enable row level security;
revoke all on public.ops_minute from public,anon,authenticated,service_role;
create function public.ops_record(metric jsonb) returns jsonb
language plpgsql security definer set search_path='' set lock_timeout='250ms' as $$
declare
 stamp timestamptz:=date_trunc('minute',now());
 code int:=(metric->>'status')::int;
 ms int:=(metric->>'ms')::int;
 label text:=metric->>'service';
begin
 if label not in ('Learning','AI generation','Video access','Payments','Support','Profile','Admin','Payment webhook')
 or code not between 100 and 599 or ms not between 0 and 600000 then raise exception 'Invalid metric';end if;
 insert into public.ops_minute as m(bucket,service,errors,limited,rejected,elapsed,slowest,inputs,outputs)
 values(stamp,label,(code>=500)::int,(code=429)::int,(code between 400 and 499 and code<>429)::int,
 ms,ms,greatest(0,(metric->>'input')::int),greatest(0,(metric->>'output')::int))
 on conflict(bucket,service) do update set requests=m.requests+1,errors=m.errors+excluded.errors,
 limited=m.limited+excluded.limited,rejected=m.rejected+excluded.rejected,elapsed=m.elapsed+excluded.elapsed,
 slowest=greatest(m.slowest,excluded.slowest),inputs=m.inputs+excluded.inputs,outputs=m.outputs+excluded.outputs;
 if exists(select 1 from public.ops_minute where bucket<stamp-interval '24 hours' limit 1) then
 delete from public.ops_minute where bucket<stamp-interval '24 hours';
 end if;
return '{}'::jsonb;
end $$;
create function public.ops_summary(p_uid text,p_email text,p_verified boolean,p_command jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 gate jsonb:=public.staff_console(p_uid,p_email,p_verified,'{"action":"access"}'::jsonb);
 minutes int:=case when p_command->>'minutes'='1440' then 1440 else 15 end;
begin
 if gate->>'access' is distinct from 'admin' then return gate;end if;
 return jsonb_build_object('access','admin','at',now(),'minutes',minutes,
 'bytes',pg_database_size(current_database()),
 'connections',pg_stat_get_db_numbackends((select oid from pg_database where datname=current_database())),
 'services',coalesce((select jsonb_agg(to_jsonb(r) order by service) from (
 select service,sum(requests) as requests,sum(errors) as errors,sum(limited) as limited,
 sum(rejected) as rejected, round(sum(elapsed)/sum(requests)) as average,max(slowest) as peak,
 sum(inputs) as inputs,sum(outputs) as outputs,max(bucket) as latest
 from public.ops_minute where bucket>=date_trunc('minute',now())-make_interval(mins=>minutes-1)
 group by service) r),'[]'::jsonb));
end $$;
revoke all on function public.ops_record(jsonb),public.ops_summary(text,text,boolean,jsonb) from public,anon,authenticated;
grant execute on function public.ops_record(jsonb),public.ops_summary(text,text,boolean,jsonb) to service_role;
