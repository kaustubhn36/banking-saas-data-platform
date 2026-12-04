#!/usr/bin/env bash
# =============================================================================
# Module 5: run T-SQL against the card database as the SQL admin, with the
# password read from Key Vault (never typed or shown).
#
#   bash scripts/azure/sql_run.sh sql/azure_sql/04_card_activity.sql   # run a file
#   bash scripts/azure/sql_run.sh                                      # interactive
#
# Interactive sqlcmd: type a statement, then GO on its own line to run it.
# Type  :quit  (or press Ctrl+D) to leave.
# =============================================================================
set -euo pipefail
# shellcheck source=scripts/azure/config.sh
source "$(dirname "$0")/config.sh"

command -v sqlcmd >/dev/null || { echo "sqlcmd not found (Cloud Shell includes it)."; exit 1; }
SQLCMDPASSWORD=$(az keyvault secret show --vault-name "$KV" --name "$SECRET_SQL_ADMIN" --query value -o tsv)
export SQLCMDPASSWORD

conn=(-S "tcp:${SQL_SERVER}.database.windows.net,1433" -d "$SQL_DB" -U "$SQL_ADMIN_USER" -I -l 60)
if [ $# -gt 0 ]; then
  [ -f "$1" ] || { echo "File not found: $1 (run from the repository root)"; exit 1; }
  # -W trims trailing spaces and -s ' | ' separates columns, so results are readable
  sqlcmd "${conn[@]}" -b -W -s ' | ' -i "$1"
else
  echo "Connected to $SQL_DB. Type T-SQL, then GO on its own line. :quit to leave."
  sqlcmd "${conn[@]}" -W -s ' | '
fi
