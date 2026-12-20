#!/bin/bash
# Isolated PostgreSQL and loopback-only HTTP. No hosted credentials or remote target.
set -euo pipefail
cd "$(dirname "$0")/../.."
bin=${PG_BIN:-$(pg_config --bindir)}
deno=${DENO_BIN:-deno}
stage=$(mktemp -d "$(cd /tmp && pwd -P)/xch-stage.XXXXXX")
unset PGHOST PGPORT PGUSER PGPASSWORD PGDATABASE PGSERVICE PGSSLMODE SUPABASE_URL SUPABASE_SERVICE_ROLE_KEY RAZORPAY_KEY_ID RAZORPAY_KEY_SECRET RAZORPAY_MODE RAZORPAY_WEBHOOK_SECRET JARVISLABS_API_KEY
cleanup(){
  if [[ -n "${pid:-}" ]];then kill "$pid" 2>/dev/null || true;fi
  if [[ -f "$stage/data/postmaster.pid" ]];then "$bin/pg_ctl" -D "$stage/data" -m fast stop || return;fi
  if [[ "$stage" == */xch-stage.?????? ]];then python3 -c 'import shutil,sys;shutil.rmtree(sys.argv[1])' "$stage";fi
}
trap cleanup EXIT
start(){ "$bin/pg_ctl" -D "$stage/data" -l "$stage/pg.log" -o "-k $stage -h '' -c max_connections=125 -c max_wal_size=128MB -c min_wal_size=32MB" start; }
"$bin/initdb" -D "$stage/data" -U postgres --locale=C --encoding=UTF8 -A trust
start
cp tools/staging/{load.cjs,http.cjs,server.ts,restore.cjs,race.cjs,verify.cjs} "$stage/"
mkdir -p "$stage"/{_shared,learning}
cp tools/staging/fixture.ts "$stage/_shared/firebase.ts"
cp supabase/functions/_shared/{study,payments,coach,operations}.ts "$stage/_shared/"
cp supabase/functions/learning/index.ts "$stage/learning/"
bash tools/staging/gen.sh >"$stage/setup.sql"
echo 'insert into identity_map(user_id,firebase_uid) select md5(i::text)::uuid,i::text from generate_series(1,10000) i;' >>"$stage/setup.sql"
cd "$stage"
if [[ -z "${NODE_PATH:-}" ]]; then npm install --ignore-scripts --no-audit --no-fund pg@8;fi
node load.cjs
"$bin/pg_ctl" -D "$stage/data" -m fast stop
mv data backup
cp -R backup data
start
node restore.cjs
node race.cjs
if [[ "${SKIP_HTTP_BENCH:-}" == 1 ]];then exit 0;fi
env -i HOME="$HOME" PATH="$PATH" STAGE_SOCKET="$stage" "$deno" run --allow-env --allow-read="$stage" --allow-write="$stage" --allow-net="127.0.0.1:18942,unix:$stage/.s.PGSQL.5432" --node-modules-dir=none server.ts &
pid=$!
for i in {1..20};do kill -0 "$pid"; if [[ -f ready ]];then break;fi;sleep 1;done
test -f ready
node http.cjs
node verify.cjs
