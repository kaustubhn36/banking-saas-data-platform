#!/usr/bin/env bash
# =============================================================================
# Module 4: verify the PostgreSQL core-banking database. Read-only.
# Prints PASS / WARN / FAIL; never prints a password.
#
#   bash scripts/azure/06_verify_postgres.sh
# =============================================================================
set -uo pipefail
# shellcheck source=scripts/azure/config.sh
source "$(dirname "$0")/config.sh"

pass=0; warn=0; fail=0
ok()   { printf 'PASS  %s\n' "$1"; pass=$((pass + 1)); }
note() { printf 'WARN  %s\n' "$1"; warn=$((warn + 1)); }
bad()  { printf 'FAIL  %s\n' "$1"; fail=$((fail + 1)); }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (found: ${2:-nothing}, expected: $3)"; fi; }

echo "Checking Module 4 PostgreSQL: $PG_SERVER / $PG_DB"
echo

# 1. Server --------------------------------------------------------------------
srv() { az postgres flexible-server show --resource-group "$RG" --name "$PG_SERVER" --query "$1" -o tsv 2>/dev/null; }
state=$(srv state)
if [ -z "$state" ]; then
  bad "server $PG_SERVER not found"; echo; echo "Result: $pass passed, $warn warnings, $fail failed"; exit 0
fi
ok "server $PG_SERVER exists"
if [ "$state" != "Ready" ]; then
  bad "server state is $state: start it with  bash scripts/azure/pg_power.sh start"
  echo; echo "Result: $pass passed, $warn warnings, $fail failed"; exit 0
fi
ok "server state Ready"
check "PostgreSQL version" "$(srv version)" "$PG_VERSION"
check "compute tier (cheapest)" "$(srv sku.tier)" "Burstable"
ha=$(srv highAvailability.mode)
check "high availability off (dev)" "${ha:-Disabled}" "Disabled"
check "backup retention days" "$(srv backup.backupRetentionDays)" "7"
rules=$(az postgres flexible-server firewall-rule list --resource-group "$RG" --server-name "$PG_SERVER" --query "length(@)" -o tsv 2>/dev/null)
open_all=$(az postgres flexible-server firewall-rule list --resource-group "$RG" --server-name "$PG_SERVER" \
             --query "length([?startIpAddress=='0.0.0.0' && endIpAddress=='255.255.255.255'])" -o tsv 2>/dev/null)
if [ "${open_all:-0}" != "0" ]; then bad "a firewall rule allows the whole internet (0.0.0.0-255.255.255.255): delete it"
else ok "firewall: $rules rule(s), none open to the whole internet"; fi

# 2. Inside the database -------------------------------------------------------------
PGPASSWORD=$(az keyvault secret show --vault-name "$KV" --name "$SECRET_PG_ADMIN" --query value -o tsv 2>/dev/null)
export PGHOST="${PG_SERVER}.postgres.database.azure.com" PGPORT=5432 PGDATABASE="$PG_DB" \
       PGUSER="$PG_ADMIN_USER" PGSSLMODE=require PGPASSWORD PGCONNECT_TIMEOUT=15
q() { psql -X -A -t -q -c "$1" 2>/dev/null; }

if [ "$(q 'SELECT 1')" != "1" ]; then
  bad "can't connect to $PG_DB. New Cloud Shell session? Re-run 05_postgres.sh to add this session's IP to the firewall"
  echo; echo "Result: $pass passed, $warn warnings, $fail failed"; exit 0
fi
ok "connected to $PG_DB over TLS"

check "schemas platform, ref, core, staging, util" \
  "$(q "SELECT count(*) FROM pg_namespace WHERE nspname IN ('platform','ref','core','staging','util')")" "5"
check "lookup tables in ref" "$(q "SELECT count(*) FROM pg_tables WHERE schemaname = 'ref'")" "9"
check "tenants"             "$(q 'SELECT count(*) FROM platform.tenant')" "3"
check "branches loaded"     "$(q 'SELECT count(*) FROM core.branch')"     "18"
check "customers loaded"    "$(q 'SELECT count(*) FROM core.customer')"   "596"
check "accounts loaded"     "$(q 'SELECT count(*) FROM core.account')"    "890"
check "loans loaded"        "$(q 'SELECT count(*) FROM core.loan')"       "146"
check "rows rejected in the latest load" \
  "$(q 'SELECT count(*) FROM staging.load_reject WHERE batch_id = (SELECT max(batch_id) FROM staging.load_batch)')" "19"
check "newer version won (T002/C00065 phone)" \
  "$(q "SELECT phone FROM core.customer WHERE tenant_id = 'T002' AND customer_id = 'C00065'")" "+91-9000000001"
check "row-level security enabled on tenant tables" \
  "$(q "SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE c.relrowsecurity AND (n.nspname, c.relname) IN
        (('platform','tenant'),('core','branch'),('core','customer'),('core','account'),('core','loan'))")" "5"
check "RLS policies (2 per table)" \
  "$(q "SELECT count(*) FROM pg_policies WHERE schemaname IN ('platform','core')")" "10"
check "RLS: app role sees 0 rows when no tenant is set" \
  "$(q "SET ROLE app_tenant_user; SELECT count(*) FROM core.customer;")" "0"
check "RLS: app role as T002 sees only T002" \
  "$(q "SET ROLE app_tenant_user; SET app.tenant_id = 'T002'; SELECT string_agg(DISTINCT tenant_id, ',') FROM core.customer;")" "T002"
check "updated_at indexes for incremental loads" \
  "$(q "SELECT count(*) FROM pg_indexes WHERE schemaname = 'core' AND indexname LIKE '%updated_at'")" "4"

echo
echo "Result: $pass passed, $warn warnings, $fail failed"
[ "$fail" -eq 0 ] && echo "Module 4 database looks good. Stop the server when you're done: bash scripts/azure/pg_power.sh stop" \
                  || echo "Fix the FAIL lines, then run this again."
