-- Hosted Postgres maintenance. PGlite tests the underlying cleanup separately.
create extension if not exists pg_cron;
select cron.schedule('xch-evidence-expiry','*/15 * * * *',$job$
 update public.call_reports set clip=null where clip is not null and created_at<=now()-interval '7 days';
 delete from public.call_presence where valid_until<now()-interval '10 minutes';
$job$);
