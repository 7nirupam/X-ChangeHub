#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
id=$(docker run -d --rm --network none --cpus 2 --memory 768m --tmpfs /var/lib/postgresql/data:size=300m -e POSTGRES_HOST_AUTH_METHOD=trust postgres:17-alpine -c max_connections=130)
trap 'docker stop -t 2 "$id" >/dev/null' EXIT
for i in {1..30}; do if docker exec "$id" pg_isready -U postgres >/dev/null; then break; fi; sleep 1; done
{
cat <<'SQL'
create role anon;create role authenticated;create role service_role bypassrls;
create schema auth;create table auth.users(id uuid primary key,email text);
create function auth.uid() returns uuid language sql as $$select current_setting('test.uid')::uuid$$;
grant usage on schema auth to authenticated;
SQL
for f in supabase/migrations/*.sql;do [[ "$f" == *clip_expiry* ]] || cat "$f"; echo;done
cat <<'SQL'
insert into auth.users select md5(i::text)::uuid,i||'@invalid.example' from generate_series(1,10000) i;
insert into profiles(id,display_name) select id,'Member' from auth.users;
insert into subscriptions select id,now()+interval '30 days' from auth.users;
insert into support_tickets(user_id,payload) select id,'{"message":"Booking"}' from auth.users;
insert into discussions(user_id,payload) select id,'{"topic":"Careers","body":"Example"}' from auth.users;
insert into listings(kind,title,description,host_id,capacity,published,starts_at) select 'workshop','Session','Example',md5('1')::uuid,20,true,now()+interval '1 hour' from generate_series(1,20);
analyze;
SQL
} | docker exec -i "$id" psql -q -v ON_ERROR_STOP=1 -U postgres
docker exec -i "$id" sh -c 'cat >/tmp/mix.sql' <<'SQL'
\set member random(1,10000)
\set choice random(1,10)
\if :choice <= 5
select member_inbox(md5(:member::text)::uuid,'{"action":"network","topic":"Careers"}');
\elif :choice <= 8
select member_inbox(md5(:member::text)::uuid,'{"action":"mySupport"}');
\else
select session_catalog(md5(:member::text)::uuid);
\endif
SQL
for c in 1 10 25 50 100; do
echo "Concurrent clients $c"
docker exec "$id" pgbench -U postgres -n -f /tmp/mix.sql -T 10 -c "$c" -j 2 -M prepared -l --log-prefix=/tmp/run postgres
docker exec "$id" sh -c 'awk "{print \$3}" /tmp/run.* |sort -n |awk "{a[NR]=\$1} END{print \"p95 ms\",a[int(NR*.95+1)]/1000,\"p99 ms\",a[int(NR*.99+1)]/1000}"; for f in /tmp/run.*;do unlink "$f";done'
done
