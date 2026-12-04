#!/usr/bin/env bash
# =============================================================================
# Module 5, part 1: create the two FREE data services (Azure Free Trial edition)
#
#   1. Azure SQL logical server  sql-fintrust-dev-<initials>
#        SQL admin login with the password from Key Vault, TLS 1.2,
#        public network access with ONE firewall rule for this Cloud Shell IP
#   2. Azure SQL database  sqldb-cards  on the FREE TIER:
#        General Purpose, serverless, Gen5, 2 vCores max, --use-free-limit,
#        AutoPause when the monthly free allowance is used up (never bills)
#   3. Cosmos DB account  cosmos-fintrust-dev-<initials>  with FREE TIER
#        (first 1000 RU/s and 25 GB free; one free-tier account per subscription)
#   4. Cosmos DB database  payments  (400 RU/s shared, inside the free 1000)
#      and container  payment_events  partitioned by /tenantId
#
# Every create is skipped if the resource already exists, so it is safe to
# re-run. Run from the repository root in Azure Cloud Shell (Bash):
#   bash scripts/azure/07_sql_cosmos.sh
#
# If a region refuses a service, re-run with another region for that service:
#   SQL_LOCATION=southeastasia bash scripts/azure/07_sql_cosmos.sh
#   COSMOS_LOCATION=southeastasia bash scripts/azure/07_sql_cosmos.sh
# =============================================================================
set -euo pipefail
# shellcheck source=scripts/azure/config.sh
source "$(dirname "$0")/config.sh"

step() { printf '\n=== %s ===\n' "$1"; }
fail() { printf '\nSTOPPED: %s\n' "$1"; exit 1; }

# -----------------------------------------------------------------------------
step "0. Checks"
# -----------------------------------------------------------------------------
az account show --query "{subscription:name}" -o table
[ "$(az group exists --name "$RG")" = "true" ] || fail "Resource group $RG not found: do Module 2 first."
SQL_ADMIN_PASSWORD=$(az keyvault secret show --vault-name "$KV" --name "$SECRET_SQL_ADMIN" --query value -o tsv 2>/dev/null) || true
[ -n "$SQL_ADMIN_PASSWORD" ] || fail "Can't read secret $SECRET_SQL_ADMIN from $KV. Re-run Module 2 (01_foundation.sh)."
echo "Azure SQL : server $SQL_SERVER, database $SQL_DB (free tier), region $SQL_LOCATION"
echo "Cosmos DB : account $COSMOS (free tier), region $COSMOS_LOCATION"
if [ "${CONFIRM:-}" != "yes" ]; then
  read -r -p "Continue? (yes/no) " answer
  [ "$answer" = "yes" ] || { echo "Stopped. Nothing was created."; exit 1; }
fi

# -----------------------------------------------------------------------------
step "1. Azure SQL server"
# -----------------------------------------------------------------------------
if az sql server show --resource-group "$RG" --name "$SQL_SERVER" -o none 2>/dev/null; then
  echo "exists : $SQL_SERVER"
else
  # The password comes from Key Vault into a variable: never typed, echoed or saved.
  az sql server create --resource-group "$RG" --name "$SQL_SERVER" --location "$SQL_LOCATION" \
    --admin-user "$SQL_ADMIN_USER" --admin-password "$SQL_ADMIN_PASSWORD" \
    --minimal-tls-version 1.2 --tags "${TAGS[@]}" -o none \
  || fail "Azure SQL server not created. If the message mentions the region or 'provisioning is restricted', try:
  SQL_LOCATION=southeastasia bash scripts/azure/07_sql_cosmos.sh"
  echo "created: $SQL_SERVER"
fi

MY_IP=$(curl -s https://api.ipify.org)
[[ $MY_IP =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Could not find this Cloud Shell session's public IP."
az sql server firewall-rule create --resource-group "$RG" --server "$SQL_SERVER" \
  --name cloudshell --start-ip-address "$MY_IP" --end-ip-address "$MY_IP" -o none
echo "firewall: rule 'cloudshell' allows only this Cloud Shell session"

# -----------------------------------------------------------------------------
step "2. Azure SQL database (free tier)"
# -----------------------------------------------------------------------------
if az sql db show --resource-group "$RG" --server "$SQL_SERVER" --name "$SQL_DB" -o none 2>/dev/null; then
  echo "exists : $SQL_DB"
else
  az sql db create --resource-group "$RG" --server "$SQL_SERVER" --name "$SQL_DB" \
    --edition GeneralPurpose --family Gen5 --capacity 2 --compute-model Serverless \
    --use-free-limit --free-limit-exhaustion-behavior AutoPause \
    --backup-storage-redundancy Local --tags "${TAGS[@]}" -o none \
  || fail "Free Azure SQL database not created. Paste the message above. (Each subscription
  can have 10 free databases, all in the region of the first one.)"
  echo "created: $SQL_DB"
fi
az sql db show --resource-group "$RG" --server "$SQL_SERVER" --name "$SQL_DB" -o table \
  --query "{database:name, status:status, tier:currentSku.tier, vCores:currentSku.capacity, freeLimit:useFreeLimit, whenExhausted:freeLimitExhaustionBehavior}"

# -----------------------------------------------------------------------------
step "3. Cosmos DB account (free tier, first time: 5-10 minutes)"
# -----------------------------------------------------------------------------
if az cosmosdb show --resource-group "$RG" --name "$COSMOS" -o none 2>/dev/null; then
  echo "exists : $COSMOS"
else
  az cosmosdb create --resource-group "$RG" --name "$COSMOS" \
    --locations regionName="$COSMOS_LOCATION" failoverPriority=0 isZoneRedundant=False \
    --enable-free-tier true --default-consistency-level Session \
    --tags "${TAGS[@]}" --only-show-errors -o none \
  || fail "Cosmos DB account not created. Common causes:
  - 'high demand' or 'ServiceUnavailable' in the region: COSMOS_LOCATION=southeastasia bash scripts/azure/07_sql_cosmos.sh
  - 'free tier' already used by another account in this subscription: only one is allowed"
  echo "created: $COSMOS"
fi
az cosmosdb show --resource-group "$RG" --name "$COSMOS" -o table \
  --query "{account:name, freeTier:enableFreeTier, consistency:consistencyPolicy.defaultConsistencyLevel, region:locations[0].locationName}"

# -----------------------------------------------------------------------------
step "4. Cosmos DB database and container"
# -----------------------------------------------------------------------------
if az cosmosdb sql database show --resource-group "$RG" --account-name "$COSMOS" --name "$COSMOS_DB" -o none 2>/dev/null; then
  echo "exists : database $COSMOS_DB"
else
  # 400 RU/s shared by all containers in the database: inside the free 1000 RU/s.
  az cosmosdb sql database create --resource-group "$RG" --account-name "$COSMOS" \
    --name "$COSMOS_DB" --throughput 400 -o none
  echo "created: database $COSMOS_DB (400 RU/s shared)"
fi
if az cosmosdb sql container show --resource-group "$RG" --account-name "$COSMOS" \
     --database-name "$COSMOS_DB" --name "$COSMOS_CONTAINER" -o none 2>/dev/null; then
  echo "exists : container $COSMOS_CONTAINER"
else
  az cosmosdb sql container create --resource-group "$RG" --account-name "$COSMOS" \
    --database-name "$COSMOS_DB" --name "$COSMOS_CONTAINER" --partition-key-path "/tenantId" -o none
  echo "created: container $COSMOS_CONTAINER (partition key /tenantId)"
fi

echo
echo "Done: both free services exist. Paste this output to continue Module 5."
