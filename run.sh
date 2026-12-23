export MIX_ENV=test TENANT_DB_PORT=5433
mix local.hex --force >/dev/null; mix local.rebar --force >/dev/null
mix deps.get >/dev/null
BASE=$(git merge-base HEAD origin/main 2>/dev/null || git rev-parse HEAD~1)
if [ "$SHARD" = 0 ]; then
  mix compile --force --warnings-as-errors 2>&1 | tail -5
  mix format --check-formatted; echo FORMAT OK
  mix credo 2>&1 | tail -8
  mix sobelow --config | tail -5
  exit 0
fi
.github/scripts/db_images.sh POSTGRES_IMAGE=pg17 TENANT_DB_IMAGE= > /tmp/e; set -a; . /tmp/e; set +a
docker compose -f compose.dbs.yml up -d --wait --wait-timeout 300 >/dev/null 2>&1
docker compose -f compose.dbs.yml run --rm tenant_db_bootstrap >/dev/null 2>&1
epmd -daemon
set +e
T=test/realtime/tenants/janitor_test.exs
if [ "$SHARD" = 1 ]; then
  mix test --warnings-as-errors $T test/realtime/tenants/janitor 2>&1 | tail -80
  for i in 1 2 3 4 5; do mix test $T 2>&1 | grep -E 'tests?,|^  [0-9]+\) ' ; done
else
  git checkout -q $BASE -- lib config
  # the old code reads the chunk size; 1 is one task per tenant, 10 is the default
  for c in 1 10; do echo "=== WITHOUT THE FIX, chunk size $c"
    sed -i "/:janitor_chunk_size/d; s/^    Application.put_env(:realtime, :janitor_schedule_randomize, false)/&\n    Application.put_env(:realtime, :janitor_chunk_size, $c)/" $T
    mix test $T 2>&1 | grep -vE '^\s*$' | grep -E "^ +[0-9]+\) test|\*\*|Assertion|code: |left: |right: |Expected|expected|tests, |error\]" | cut -c1-230
  done
fi
true
