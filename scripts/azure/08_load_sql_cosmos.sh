#!/usr/bin/env bash
# =============================================================================
# Module 5, part 2: load both free services (Azure Free Trial edition)
#
#   Azure SQL  sqldb-cards
#     1. create the schema (sql/azure_sql/01_schema.sql) and the load
#        procedures (02_load.sql)
#     2. copy tenants.csv and card_transactions.csv into staging tables
#     3. run the load procedures: clean, check, reject, MERGE
#     4. turn on Change Data Capture (03_enable_cdc.sql)
#   Cosmos DB  payments / payment_events
#     5. give YOU the "Cosmos DB Built-in Data Contributor" role (no account keys)
#     6. upsert datasets/events/payment_events.jsonl with the Python SDK
#
# Safe to re-run: the schema is created only if missing, the loads are MERGE /
# upsert (a second run inserts nothing new), CDC is enabled only once.
# Run from the repository root in Azure Cloud Shell (Bash), after 07_sql_cosmos.sh:
#   bash scripts/azure/08_load_sql_cosmos.sh
# =============================================================================
set -euo pipefail
# shellcheck source=scripts/azure/config.sh
source "$(dirname "$0")/config.sh"

step() { printf '\n=== %s ===\n' "$1"; }
fail() { printf '\nSTOPPED: %s\n' "$1"; exit 1; }

COSMOS_DATA_CONTRIBUTOR="00000000-0000-0000-0000-000000000002"   # built-in role id, the same in every account
SQL_DIR="sql/azure_sql"
[ -f "$SQL_DIR/01_schema.sql" ] || fail "Run this from the repository root (cd ~/banking-saas-data-platform)."

# -----------------------------------------------------------------------------
step "0. Checks"
# -----------------------------------------------------------------------------
command -v sqlcmd >/dev/null || fail "sqlcmd not found. Cloud Shell includes it; on a laptop install go-sqlcmd."
command -v python3 >/dev/null || fail "python3 not found."
az sql db show --resource-group "$RG" --server "$SQL_SERVER" --name "$SQL_DB" -o none 2>/dev/null \
  || fail "Database $SQL_DB on $SQL_SERVER not found: run 07_sql_cosmos.sh first."
az cosmosdb show --resource-group "$RG" --name "$COSMOS" -o none 2>/dev/null \
  || fail "Cosmos DB account $COSMOS not found: run 07_sql_cosmos.sh first."
# The password goes from Key Vault into SQLCMDPASSWORD, which sqlcmd reads.
# It is never typed, printed or put on a command line.
SQLCMDPASSWORD=$(az keyvault secret show --vault-name "$KV" --name "$SECRET_SQL_ADMIN" --query value -o tsv 2>/dev/null) || true
[ -n "$SQLCMDPASSWORD" ] || fail "Can't read secret $SECRET_SQL_ADMIN from $KV."
export SQLCMDPASSWORD
echo "ok: sqlcmd, python3, $SQL_SERVER/$SQL_DB, $COSMOS, Key Vault secret"

# sqlcmd with: -b stop on the first error, -I quoted identifiers on (needed for
# indexes and CDC), -l 60 login timeout (a paused free database takes time to wake).
sql() { sqlcmd -S "tcp:${SQL_SERVER}.database.windows.net,1433" -d "$SQL_DB" \
               -U "$SQL_ADMIN_USER" -b -I -l 60 "$@"; }

# -----------------------------------------------------------------------------
step "1. Firewall rule for this Cloud Shell session"
# -----------------------------------------------------------------------------
# Cloud Shell gets a new public IP in every new session, so refresh the rule.
MY_IP=$(curl -s https://api.ipify.org)
[[ $MY_IP =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Could not find this Cloud Shell session's public IP."
az sql server firewall-rule create --resource-group "$RG" --server "$SQL_SERVER" \
  --name cloudshell --start-ip-address "$MY_IP" --end-ip-address "$MY_IP" -o none
echo "firewall: rule 'cloudshell' updated for this session"

# The free serverless database pauses when idle. The first login wakes it up;
# that can take a minute, so try a few times.
for attempt in 1 2 3 4 5 6; do
  if sql -h -1 -Q "SET NOCOUNT ON; SELECT 'connected to ' + DB_NAME();" 2>/dev/null; then break; fi
  [ "$attempt" = 6 ] && fail "Can't connect to $SQL_DB. Wait a minute and re-run. If it says the free
  allowance is used up, the database stays paused until next month (no bill)."
  echo "  database is waking up ($attempt/6), waiting 20 seconds..."
  sleep 20
done

# -----------------------------------------------------------------------------
step "2. Schema and load procedures"
# -----------------------------------------------------------------------------
sql -i "$SQL_DIR/01_schema.sql"
echo "ok: 01_schema.sql (schemas ref, cards, staging; lookup rows; tables)"
sql -i "$SQL_DIR/02_load.sql"
echo "ok: 02_load.sql (procedures staging.usp_load_tenants, staging.usp_load_card_transactions)"

# -----------------------------------------------------------------------------
step "3. Copy the CSV files into staging (raw text, as received)"
# -----------------------------------------------------------------------------
TMP_SQL=$(mktemp --suffix=.sql)
trap 'rm -f "$TMP_SQL"' EXIT
python3 scripts/python/csv_to_sql_inserts.py datasets/tenants.csv staging.tenants_raw > "$TMP_SQL"
sql -i "$TMP_SQL"
python3 scripts/python/csv_to_sql_inserts.py datasets/azure_sql/card_transactions.csv staging.card_transactions_raw > "$TMP_SQL"
sql -i "$TMP_SQL"

# -----------------------------------------------------------------------------
step "4. Load: staging -> ref.tenant and cards.card_transaction"
# -----------------------------------------------------------------------------
sql -W -s ' | ' -Q "SET NOCOUNT ON; EXEC staging.usp_load_tenants; EXEC staging.usp_load_card_transactions;"
echo
echo "Rejected rows in this load:"
sql -W -s ' | ' -Q "SET NOCOUNT ON; SELECT tenant_id, business_key, reason FROM staging.load_reject
                    WHERE batch_id = (SELECT MAX(batch_id) FROM staging.load_batch) ORDER BY business_key;"

# -----------------------------------------------------------------------------
step "5. Turn on Change Data Capture"
# -----------------------------------------------------------------------------
sql -W -s ' | ' -i "$SQL_DIR/03_enable_cdc.sql"

# -----------------------------------------------------------------------------
step "6. Cosmos DB: data role for you (Microsoft Entra ID, no keys)"
# -----------------------------------------------------------------------------
MY_ID=$(az ad signed-in-user show --query id -o tsv 2>/dev/null) || true
[ -n "$MY_ID" ] || fail "Can't read your Entra ID object id (az ad signed-in-user show)."
has_role=$(az cosmosdb sql role assignment list --resource-group "$RG" --account-name "$COSMOS" \
  --query "length([?principalId=='$MY_ID' && ends_with(roleDefinitionId, '$COSMOS_DATA_CONTRIBUTOR')])" -o tsv)
if [ "${has_role:-0}" != "0" ]; then
  echo "exists : Cosmos DB Built-in Data Contributor for you"
else
  az cosmosdb sql role assignment create --resource-group "$RG" --account-name "$COSMOS" \
    --role-definition-id "$COSMOS_DATA_CONTRIBUTOR" --principal-id "$MY_ID" --scope "/" -o none
  echo "created: Cosmos DB Built-in Data Contributor for you (can take a few minutes to work)"
fi

# -----------------------------------------------------------------------------
step "7. Cosmos DB: upsert the payment events"
# -----------------------------------------------------------------------------
if ! python3 -c "import azure.cosmos, azure.identity" 2>/dev/null; then
  echo "installing the Python packages azure-cosmos and azure-identity (once)..."
  pip install --user --quiet azure-cosmos azure-identity 2>/dev/null \
    || pip install --user --quiet --break-system-packages azure-cosmos azure-identity
fi
ENDPOINT=$(az cosmosdb show --resource-group "$RG" --name "$COSMOS" --query documentEndpoint -o tsv)
python3 scripts/python/load_payment_events.py "$ENDPOINT"

echo
echo "Done: Azure SQL loaded with CDC on, Cosmos DB loaded. Next: lab Step 5 (card activity)."
