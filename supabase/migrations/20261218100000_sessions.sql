-- All booking decisions are made after verified identity resolution in the Edge Function.

alter table public.payments add column admin_trial boolean not null default false,
 add constraint isolated_trial check(not admin_trial or (sandbox and plan_id is not null and plan_days is null));
create function public.trial_order(actor uuid,product text,quoted int)
returns jsonb language plpgsql security definer set search_path='' as $$
declare p public.payments%rowtype; price int;
begin
 if not exists(select 1 from public.staff_roles s join auth.users u on u.id=s.user_id
 where s.user_id=actor and s.role='admin' and lower(u.email)='disabled-admin@example.invalid') then
 return '{"state":"unavailable"}'; end if;
 perform pg_advisory_xact_lock(hashtextextended(actor::text,1));
 select amount_paise into price from public.plans where active and id=product and days>0;
 if price is null or price<100 or price is distinct from quoted then return '{"state":"unavailable"}'; end if;
 select * into p from public.payments where user_id=actor and state='pending' and admin_trial and plan_id=product
 and hold_until>now() order by created_at desc limit 1;
 if found then
 if p.provider_order is null or p.amount_paise<>price then return '{"state":"waiting"}'; end if;
 return jsonb_build_object('state','checkout','id',p.id,'order',p.provider_order,'amount',price);
 end if;
 if (select count(*) from public.payments where user_id=actor and created_at>now()-interval '15 minutes')>=5 then return '{"state":"limited"}'; end if;
 insert into public.payments(id,user_id,plan_id,amount_paise,hold_until,sandbox,admin_trial)
 values(gen_random_uuid()::text,actor,product,price,now()+interval '15 minutes',true,true) returning * into p;
 return jsonb_build_object('state','create','id',p.id,'amount',price);
end $$;
revoke all on function public.trial_order(uuid,text,int) from public,anon,authenticated;
grant execute on function public.trial_order(uuid,text,int) to service_role;
create index payment_holds on public.payments(listing_id,hold_until) where state='pending';
create index pending_by_account on public.payments(user_id,created_at desc) where state='pending';
create index upcoming_sessions on public.listings(starts_at,id) where published;
create function public.session_catalog(actor uuid)
returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(to_jsonb(r) order by r.starts_at,r.id),'[]') from (
 select l.id,l.title,l.description,l.kind,l.amount_paise,l.starts_at,
 l.host_id=actor as hosting,coalesce(b.confirmed,false) as booked,
 now() between l.starts_at-interval '15 minutes' and l.starts_at+interval '2 hours' as joinable,
 exists(select 1 from public.payments p where p.user_id=actor and p.listing_id=l.id and p.state='pending' and p.hold_until>now()) as reserved,
 greatest(0,coalesce(l.capacity,10000)-
 (select count(*) from public.bookings z where z.listing_id=l.id and z.confirmed)-
 (select count(*) from public.payments p where p.listing_id=l.id and p.state='pending' and p.hold_until>now())) as seats
 from public.listings l left join public.bookings b on b.listing_id=l.id and b.user_id=actor
 where l.published and l.host_id is not null and l.starts_at>now()-interval '2 hours'
 and (l.starts_at>now() or l.host_id=actor or b.confirmed)
 order by (l.host_id=actor or coalesce(b.confirmed,false)) desc,l.starts_at,l.id limit 200
 ) r
$$;
create function public.session_access(actor uuid, item uuid, category text)
returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('host',host_id=actor,'expires',floor(extract(epoch from starts_at+interval '2 hours')))
 from public.listings l where id=item and published and host_id is not null
 and category=case when l.kind='mentor' then 'mentor' else 'event' end
 and now() between starts_at-interval '15 minutes' and starts_at+interval '2 hours'
 and (host_id=actor or exists(select 1 from public.bookings b where b.user_id=actor and b.listing_id=l.id and b.confirmed))
$$;
create function public.start_purchase(actor uuid, product text, is_plan boolean, quoted int, allow_test boolean)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 l public.listings%rowtype; plan public.plans%rowtype; p public.payments%rowtype;
 paid boolean; amount integer; deadline timestamptz:=now()+interval '15 minutes';
begin
 perform pg_advisory_xact_lock(hashtextextended(actor::text,1));
 select exists(select 1 from public.subscriptions where user_id=actor and expires_at>now()) into paid;
 if is_plan then
   if paid then return '{"state":"active"}'; end if;
   select * into plan from public.plans where id=product and active and days>0 and amount_paise>0 for share;
   if not found then return '{"state":"unavailable"}'; end if;
   amount:=plan.amount_paise;
 else
   select * into l from public.listings where id=product::uuid and published and host_id is not null and starts_at>now() for update;
   if not found then return '{"state":"unavailable"}'; end if;
   if l.host_id=actor or exists(select 1 from public.bookings where user_id=actor and listing_id=l.id and confirmed)
     then return '{"state":"booked"}'; end if;
   amount:=case when paid then 0 else l.amount_paise end;
   deadline:=least(deadline,l.starts_at);
 end if;
 if amount>0 and (not allow_test or quoted is distinct from amount) then return '{"state":"unavailable"}'; end if;
 select * into p from public.payments where user_id=actor and (listing_id=l.id or plan_id=plan.id)
 and (state='review' or (state='pending' and hold_until>now())) order by created_at desc limit 1 for update;
 if found then
   if p.state='review' then return '{"state":"review"}'; end if;
   if amount>0 then
     if p.amount_paise<>amount or p.provider_order is null or not p.sandbox then return '{"state":"waiting"}'; end if;
     return jsonb_build_object('state','checkout','id',p.id,'order',p.provider_order,'amount',amount);
   end if;
   update public.payments set hold_until=now() where id=p.id;
 end if;
 if not is_plan then
   if (select count(*) from public.bookings where listing_id=l.id and confirmed)+
      (select count(*) from public.payments where listing_id=l.id and state='pending' and hold_until>now())>=coalesce(l.capacity,10000)
   then return '{"state":"full"}'; end if;
   if amount=0 then
     insert into public.bookings(listing_id,user_id,confirmed) values(l.id,actor,true)
     on conflict(listing_id,user_id) do update set confirmed=true,booked_at=now();
     return '{"state":"booked"}';
   end if;
 end if;
 if amount<100 or deadline<now()+interval '1 minute' then return '{"state":"unavailable"}'; end if;
 if (select count(*) from public.payments where user_id=actor and created_at>now()-interval '15 minutes')>=5 then return '{"state":"limited"}'; end if;
 insert into public.payments(id,user_id,listing_id,plan_id,amount_paise,hold_until,plan_days,sandbox)
 values(gen_random_uuid()::text,actor,l.id,plan.id,amount,deadline,plan.days,true) returning * into p;
 return jsonb_build_object('state','create','id',p.id,'amount',amount);
end $$;
create function public.finish_purchase(actor uuid, receipt text, provider_id text, capture text, amount int)
returns jsonb language plpgsql security definer set search_path='' as $$
declare p public.payments%rowtype; l public.listings%rowtype; outcome text:='captured';
begin
 perform pg_advisory_xact_lock(hashtextextended(actor::text,1));
 select * into p from public.payments where id=receipt and user_id=actor and sandbox and provider_order=provider_id and amount_paise=amount for update;
 if not found or capture is null or capture !~ '^pay_[A-Za-z0-9]+$' then raise exception 'Unknown payment'; end if;
 if p.admin_trial then
   if p.state='pending' then
     update public.payments set state='captured',provider_capture=capture where id=p.id;
   elsif p.state<>'captured' or p.provider_capture is distinct from capture then return '{"state":"review"}'; end if;
   return '{"state":"sandbox"}';
 end if;
 if p.state<>'pending' then return jsonb_build_object('state',p.state); end if;
 if p.listing_id is not null then
   select * into l from public.listings where id=p.listing_id for update;
   if not l.published or l.host_id is null or l.starts_at<=now() or p.hold_until<=now()
    or exists(select 1 from public.bookings where listing_id=l.id and user_id=actor and confirmed)
    or exists(select 1 from public.subscriptions where user_id=actor and expires_at>now())
    or (select count(*) from public.bookings where listing_id=l.id and confirmed)>=coalesce(l.capacity,10000)
   then outcome:='review';
   else
     insert into public.bookings(listing_id,user_id,confirmed) values(l.id,actor,true)
     on conflict(listing_id,user_id) do update set confirmed=true,booked_at=now();
   end if;
 elsif p.hold_until<=now() or p.plan_days is null then outcome:='review';
 else
   insert into public.subscriptions as s(user_id,expires_at) values(actor,now()+p.plan_days*interval '1 day')
   on conflict(user_id) do update set expires_at=greatest(now(),s.expires_at)+p.plan_days*interval '1 day';
 end if;
 if outcome='review' then
   insert into public.support_tickets(user_id,payload) values(actor,jsonb_build_object('message','Payment review · '||p.id||' · Check the captured amount and booking before issuing access or a refund.'));
 end if;
 update public.payments set state=outcome,provider_capture=capture where id=p.id;
 return jsonb_build_object('state',outcome);
end $$;
revoke all on function public.session_catalog(uuid),public.session_access(uuid,uuid,text),
 public.start_purchase(uuid,text,boolean,int,boolean),public.finish_purchase(uuid,text,text,text,int) from public,anon,authenticated;
grant execute on function public.session_catalog(uuid),public.session_access(uuid,uuid,text),
 public.start_purchase(uuid,text,boolean,int,boolean),public.finish_purchase(uuid,text,text,text,int) to service_role;
