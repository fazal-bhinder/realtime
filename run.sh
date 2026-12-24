export MIX_ENV=test TENANT_DB_PORT=5433
mix local.hex --force >/dev/null; mix local.rebar --force >/dev/null; mix deps.get >/dev/null
if [ "$SHARD" = 0 ]; then
  mix compile --force --warnings-as-errors 2>&1 | tail -5; mix format --check-formatted && echo FORMAT OK
  mix credo 2>&1 | tail -8; mix sobelow --config | tail -5; exit 0
fi
.github/scripts/db_images.sh POSTGRES_IMAGE=pg17 TENANT_DB_IMAGE= > /tmp/e || true; cat /tmp/e; set -a; . /tmp/e; set +a
docker compose -f compose.dbs.yml up -d --wait --wait-timeout 300 2>&1 | tail -3
docker compose -f compose.dbs.yml run --rm tenant_db_bootstrap 2>&1 | tail -3
epmd -daemon
[ $SHARD = 2 ] && { sed -i 's/timeout: timeout,/timeout: :infinity,/' lib/realtime/tenants/janitor.ex; echo "NO TIMEOUT: new test must fail"; }
for i in 1 2 3; do mix test test/realtime/tenants/janitor_test.exs 2>&1 | grep -E "^ +[0-9]+\) test|\*\*|Assertion|code: |left: |right: |tests, |tests?,|passed" | cut -c1-230 || true; done
