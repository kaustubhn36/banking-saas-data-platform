#!/usr/bin/env bash
# =============================================================================
# Module 5: verify Azure SQL (free offer, CDC) and Cosmos DB (free tier). Read-only.
# Prints PASS / FAIL; never prints a password. Run after lab Step 6
# (04_card_activity.sql and ~30 seconds), from the repository root:
#   bash scripts/azure/09_verify_sql_cosmos.sh
# =============================================================================
set -uo pipefail
# shellcheck source=scripts/azure/config.sh
source "$(dirname "$0")/config.sh"

pass=0; fail=0
ok()    { printf 'PASS  %s\n' "$1"; pass=$((pass + 1)); }
bad()   { printf 'FAIL  %s\n' "$1"; fail=$((fail + 1)); }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (found: ${2:-nothing}, expected: $3)"; fi; }
total() { echo; echo "Result: $pass passed, $fail failed"; exit 0; }

echo "Checking Module 5: $SQL_SERVER/$SQL_DB and $COSMOS"
echo

# 1. Azure SQL resources (free offer) -------------------------------------------
db() { az sql db show --resource-group "$RG" --server "$SQL_SERVER" --name "$SQL_DB" --query "$1" -o tsv 2>/dev/null; }
[ -n "$(db name)" ] || { bad "database $SQL_DB on $SQL_SERVER not found"; total; }
ok "database $SQL_DB exists"
check "free offer on (useFreeLimit)"               "$(db useFreeLimit)" "true"
check "when the free allowance is used: AutoPause" "$(db freeLimitExhaustionBehavior)" "AutoPause"
check "serverless compute"                          "$(db currentSku.name)" "GP_S_Gen5"
check "minimum TLS 1.2" "$(az sql server show --resource-group "$RG" --name "$SQL_SERVER" --query minimalTlsVersion -o tsv 2>/dev/null)" "1.2"
open_all=$(az sql server firewall-rule list --resource-group "$RG" --server "$SQL_SERVER" \
  --query "length([?startIpAddress=='0.0.0.0' && endIpAddress=='255.255.255.255'])" -o tsv 2>/dev/null)
if [ "${open_all:-0}" != "0" ]; then bad "a firewall rule allows the whole internet: delete it"
else ok "firewall: no rule open to the whole internet"; fi

# 2. Cosmos DB resources (free tier) ---------------------------------------------
check "Cosmos DB free tier" \
  "$(az cosmosdb show --resource-group "$RG" --name "$COSMOS" --query enableFreeTier -o tsv 2>/dev/null)" "true"
check "container partition key /tenantId" \
  "$(az cosmosdb sql container show --resource-group "$RG" --account-name "$COSMOS" --database-name "$COSMOS_DB" \
      --name "$COSMOS_CONTAINER" --query "resource.partitionKey.paths[0]" -o tsv 2>/dev/null)" "/tenantId"
check "database throughput 400 RU/s (inside the free 1000)" \
  "$(az cosmosdb sql database throughput show --resource-group "$RG" --account-name "$COSMOS" --name "$COSMOS_DB" \
      --query "resource.throughput" -o tsv 2>/dev/null)" "400"

# 3. Cosmos DB documents (read-only count per tenant) ----------------------------------
ENDPOINT=$(az cosmosdb show --resource-group "$RG" --name "$COSMOS" --query documentEndpoint -o tsv 2>/dev/null)
counts=$(python3 scripts/python/load_payment_events.py "$ENDPOINT" --count 2>/dev/null | tail -1)
check "payment events stored (601 lines, 1 duplicate id)" "${counts##*total=}" "600"

# 4. Inside the database: sql/azure_sql/06_verify.sql ------------------------------
SQLCMDPASSWORD=$(az keyvault secret show --vault-name "$KV" --name "$SECRET_SQL_ADMIN" --query value -o tsv 2>/dev/null)
export SQLCMDPASSWORD
out=$(sqlcmd -S "tcp:${SQL_SERVER}.database.windows.net,1433" -d "$SQL_DB" -U "$SQL_ADMIN_USER" \
             -b -I -l 60 -h -1 -W -s '|' -i sql/azure_sql/06_verify.sql 2>&1)
rc=$?
if [ "$rc" -ne 0 ]; then
  bad "can't run 06_verify.sql. New Cloud Shell session? Re-run 08_load_sql_cosmos.sh step 1 (firewall), or wait for the paused database to wake"
  printf '%s\n' "$out" | head -5
  total
fi
while IFS='|' read -r status name result; do
  case "$status" in
    PASS) ok "$name" ;;
    FAIL) bad "$name: $result" ;;
  esac
done <<< "$out"
total
