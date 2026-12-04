#!/usr/bin/env bash
# =============================================================================
# Module 4: PostgreSQL core-banking database
#
# Creates (or checks, if they already exist):
#   1. Azure Database for PostgreSQL flexible server psql-fintrust-dev-<initials>
#      Burstable B1ms, 32 GB, no high availability, 7-day backups.
#      Admin password comes from Key Vault (made in Module 2): never typed.
#   2. A firewall rule for THIS Cloud Shell session's public IP
#   3. Database corebanking
#   4. Schemas, lookup tables, core tables, load procedure, row-level security
#      (sql/postgres/01..05)
#   5. Loads datasets/tenants.csv and datasets/postgres/*.csv
#      raw -> staging.*_raw -> core.*  (bad rows -> staging.load_reject)
#
# Safe to re-run. Takes 5–10 minutes the first time (server creation).
# Run from the repository root in Azure Cloud Shell (Bash):
#   bash scripts/azure/05_postgres.sh
# =============================================================================
set -euo pipefail
# shellcheck source=scripts/azure/config.sh
source "$(dirname "$0")/config.sh"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

step() { printf '\n=== %s ===\n' "$1"; }

# -----------------------------------------------------------------------------
step "0. Checks"
# -----------------------------------------------------------------------------
az account show --query "{subscription:name}" -o table
[ "$(az group exists --name "$RG")" = "true" ] || { echo "Resource group $RG not found: do Module 2 first."; exit 1; }
command -v psql >/dev/null || { echo "psql not found. Run this in Azure Cloud Shell (Bash)."; exit 1; }
# Read the admin password straight into a variable: it is never printed.
PG_ADMIN_PASSWORD=$(az keyvault secret show --vault-name "$KV" --name "$SECRET_PG_ADMIN" --query value -o tsv 2>/dev/null) || true
[ -n "$PG_ADMIN_PASSWORD" ] || { echo "Can't read secret $SECRET_PG_ADMIN from $KV. Re-run Module 2 (01_foundation.sh)."; exit 1; }
echo "Server: $PG_SERVER ($PG_LOCATION)  Database: $PG_DB  Admin: $PG_ADMIN_USER (password from Key Vault)"
if [ "${CONFIRM:-}" != "yes" ]; then
  read -r -p "Continue? (yes/no) " answer
  [ "$answer" = "yes" ] || { echo "Stopped. Nothing was created."; exit 1; }
fi

# -----------------------------------------------------------------------------
step "1. PostgreSQL flexible server (first time: 5–10 minutes)"
# -----------------------------------------------------------------------------
srv_state() { az postgres flexible-server show --resource-group "$RG" --name "$PG_SERVER" --query state -o tsv 2>/dev/null || true; }

# A create that failed (for example SkuNotAvailable) can leave a server that
# Azure is still deleting. Wait for it to disappear before creating a new one.
state=$(srv_state)
waited=0
while [ "$state" = "Dropping" ] && [ "$waited" -lt 30 ]; do
  echo "  a failed earlier attempt is still being deleted by Azure (state Dropping): waiting... ($waited/30)"
  sleep 20; waited=$((waited + 1)); state=$(srv_state)
done
[ "$state" = "Dropping" ] && { echo "Still Dropping after 10 minutes. Wait a few minutes and run this script again."; exit 1; }

if [ -n "$state" ]; then
  echo "exists : $PG_SERVER (state $state)"
  existing_location=$(az postgres flexible-server show --resource-group "$RG" --name "$PG_SERVER" --query location -o tsv | tr -d ' ' | tr '[:upper:]' '[:lower:]')
  [ "$existing_location" = "$PG_LOCATION" ] || echo "  note: the server is in $existing_location, not $PG_LOCATION. Using the existing server."
else
  # --admin-password must be passed on the command line here. It comes from Key
  # Vault into a variable, so it is not typed, echoed or saved in history.
  # --public-access Enabled: reachable over the internet, but only from IPs that
  # a firewall rule allows. There are no rules yet, so nobody can connect until
  # step 2 adds this Cloud Shell session's IP. (Careful: in current Azure CLI
  # versions "None" means "Disabled", which blocks firewall rules completely.)
  az postgres flexible-server create --resource-group "$RG" --name "$PG_SERVER" --location "$PG_LOCATION" \
    --tier Burstable --sku-name "$PG_SKU" --storage-size 32 --version "$PG_VERSION" \
    --admin-user "$PG_ADMIN_USER" --admin-password "$PG_ADMIN_PASSWORD" \
    --public-access Enabled --backup-retention 7 \
    --tags "${TAGS[@]}" --yes -o none \
  || { echo
       echo "Create failed. If it says SkuNotAvailable, Azure has no spare $PG_SKU capacity there right now."
       echo "Azure deletes the failed server by itself (state Dropping). Then try another size or region, e.g.:"
       echo "  PG_SKU=Standard_B2s bash scripts/azure/05_postgres.sh"
       echo "  PG_LOCATION=northeurope bash scripts/azure/05_postgres.sh"
       exit 1; }
  echo "created: $PG_SERVER"
  state=$(srv_state)
fi

if [ "$state" = "Stopped" ]; then
  echo "Server is stopped: starting it (about 2 minutes)..."
  az postgres flexible-server start --resource-group "$RG" --name "$PG_SERVER" -o none
fi
# Servers created with an older version of this script have public access off.
public=$(az postgres flexible-server show --resource-group "$RG" --name "$PG_SERVER" --query network.publicNetworkAccess -o tsv)
if [ "$public" = "Disabled" ]; then
  echo "Public access is Disabled (firewall rules can't work): turning it on, still with no open rules..."
  az postgres flexible-server update --resource-group "$RG" --name "$PG_SERVER" --public-access Enabled --yes -o none
fi
az postgres flexible-server show --resource-group "$RG" --name "$PG_SERVER" -o table \
  --query "{name:name, state:state, version:version, sku:sku.name, storageGB:storage.storageSizeGb, ha:highAvailability.mode, publicAccess:network.publicNetworkAccess}"

# -----------------------------------------------------------------------------
step "2. Firewall: allow this Cloud Shell session"
# -----------------------------------------------------------------------------
MY_IP=$(curl -s https://api.ipify.org)
[[ $MY_IP =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Could not find this session's public IP."; exit 1; }
az postgres flexible-server firewall-rule create --resource-group "$RG" --server-name "$PG_SERVER" \
  --name cloudshell --start-ip-address "$MY_IP" --end-ip-address "$MY_IP" -o none
echo "rule 'cloudshell' allows this session's IP (it changes with each new Cloud Shell session)"

# -----------------------------------------------------------------------------
step "3. Database $PG_DB"
# -----------------------------------------------------------------------------
if az postgres flexible-server db show --resource-group "$RG" --server-name "$PG_SERVER" --name "$PG_DB" -o none 2>/dev/null; then
  echo "exists : $PG_DB"
else
  az postgres flexible-server db create --resource-group "$RG" --server-name "$PG_SERVER" --name "$PG_DB" -o none
  echo "created: $PG_DB"
fi

# -----------------------------------------------------------------------------
step "4. Schema: sql/postgres/01..05"
# -----------------------------------------------------------------------------
export PGHOST="${PG_SERVER}.postgres.database.azure.com" PGPORT=5432 PGDATABASE="$PG_DB" \
       PGUSER="$PG_ADMIN_USER" PGSSLMODE=require PGPASSWORD="$PG_ADMIN_PASSWORD" \
       PGOPTIONS='-c client_min_messages=warning'
psql_run() { psql -v ON_ERROR_STOP=1 -q "$@"; }
for f in "$REPO_ROOT"/sql/postgres/0[1-5]_*.sql; do
  psql_run -f "$f"
  echo "applied: $(basename "$f")"
done

# -----------------------------------------------------------------------------
step "5. Load the CSV files"
# -----------------------------------------------------------------------------
load_raw() {   # <staging table> <csv file>
  psql_run -c "TRUNCATE staging.$1" -c "\copy staging.$1 FROM '$2' WITH (FORMAT csv, HEADER true)"
  echo "copied : $(basename "$2") -> staging.$1"
}
load_raw tenants_raw   "$REPO_ROOT/datasets/tenants.csv"
load_raw branches_raw  "$REPO_ROOT/datasets/postgres/branches.csv"
load_raw customers_raw "$REPO_ROOT/datasets/postgres/customers.csv"
load_raw accounts_raw  "$REPO_ROOT/datasets/postgres/accounts.csv"
load_raw loans_raw     "$REPO_ROOT/datasets/postgres/loans.csv"
psql_run -c "CALL staging.load_all()"
psql -c "SELECT * FROM staging.load_summary"

echo
echo "Next: explore with psql (lab step 5), then run  bash scripts/azure/06_verify_postgres.sh"
echo "Cost tip: stop the server when you finish studying:  bash scripts/azure/pg_power.sh stop"
