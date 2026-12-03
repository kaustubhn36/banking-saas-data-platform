#!/usr/bin/env bash
# =============================================================================
# Start, stop or check the PostgreSQL server. A stopped server costs only its
# storage. Azure starts a stopped server again automatically after 7 days, so
# check it now and then.
#
#   bash scripts/azure/pg_power.sh status
#   bash scripts/azure/pg_power.sh stop
#   bash scripts/azure/pg_power.sh start
# =============================================================================
set -euo pipefail
# shellcheck source=scripts/azure/config.sh
source "$(dirname "$0")/config.sh"

action="${1:-status}"
case "$action" in
  start|stop)
    if [ "$action" = start ]; then verb="Starting"; else verb="Stopping"; fi
    echo "$verb $PG_SERVER (1–3 minutes)..."
    az postgres flexible-server "$action" --resource-group "$RG" --name "$PG_SERVER" -o none ;;
  status) ;;
  *) echo "Usage: bash scripts/azure/pg_power.sh [status|start|stop]"; exit 1 ;;
esac
az postgres flexible-server show --resource-group "$RG" --name "$PG_SERVER" --query "{server:name, state:state}" -o table
