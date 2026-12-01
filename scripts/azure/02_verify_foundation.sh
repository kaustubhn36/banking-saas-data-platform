#!/usr/bin/env bash
# =============================================================================
# Module 2: verify the foundation. Read-only: changes nothing.
#
# Prints PASS / WARN / FAIL for each check. It never prints a secret value,
# so the output is safe to paste when you report back.
#
#   bash scripts/azure/02_verify_foundation.sh
# =============================================================================
set -uo pipefail
# shellcheck source=scripts/azure/config.sh
source "$(dirname "$0")/config.sh"

pass=0; warn=0; fail=0
ok()   { printf 'PASS  %s\n' "$1"; pass=$((pass + 1)); }
note() { printf 'WARN  %s\n' "$1"; warn=$((warn + 1)); }
bad()  { printf 'FAIL  %s\n' "$1"; fail=$((fail + 1)); }

echo "Checking Module 2 foundation in subscription: $(az account show --query name -o tsv)"
echo

# 1. Resource group, region, tags --------------------------------------------
if [ "$(az group exists --name "$RG")" = "true" ]; then
  ok "resource group $RG exists"
  loc=$(az group show --name "$RG" --query location -o tsv)
  [ "$loc" = "$LOCATION" ] && ok "region is $loc" || note "region is $loc (config.sh says $LOCATION)"
  for tag in project env owner costcenter; do
    value=$(az group show --name "$RG" --query "tags.$tag" -o tsv)
    [ -n "$value" ] && ok "tag $tag=$value" || bad "tag $tag is missing"
  done
else
  bad "resource group $RG not found"
fi

# 2. Budget --------------------------------------------------------------------
budgets=$(az consumption budget list --query "length(@)" -o tsv 2>/dev/null || echo "?")
if [ "$budgets" = "?" ]; then
  note "could not read budgets from the CLI: check Cost Management > Budgets in the portal"
elif [ "$budgets" -gt 0 ]; then
  ok "$budgets budget(s) found on the subscription"
else
  note "no budget at SUBSCRIPTION scope. If you made $BUDGET at billing-account scope, recreate it with Scope = your subscription (lab step 2)"
fi

# 3. Providers -----------------------------------------------------------------
for ns in Microsoft.KeyVault Microsoft.ManagedIdentity Microsoft.Storage Microsoft.Synapse \
          Microsoft.DBforPostgreSQL Microsoft.Sql Microsoft.DocumentDB Microsoft.Web \
          Microsoft.EventGrid Microsoft.Insights Microsoft.OperationalInsights; do
  state=$(az provider show --namespace "$ns" --query registrationState -o tsv 2>/dev/null)
  if [ "$state" = "Registered" ]; then ok "provider $ns"
  elif [ "$state" = "Registering" ]; then note "provider $ns still registering (re-check in 10 min)"
  else bad "provider $ns is '$state'"; fi
done

# 4. Managed identity ----------------------------------------------------------
uami_pid=$(az identity show --resource-group "$RG" --name "$UAMI" --query principalId -o tsv 2>/dev/null)
if [ -n "$uami_pid" ]; then ok "managed identity $UAMI exists"; else bad "managed identity $UAMI not found"; fi

# 5. Key Vault -----------------------------------------------------------------
kv_id=$(az keyvault show --name "$KV" --resource-group "$RG" --query id -o tsv 2>/dev/null)
if [ -n "$kv_id" ]; then
  ok "key vault $KV exists"
  rbac=$(az keyvault show --name "$KV" --query properties.enableRbacAuthorization -o tsv)
  [ "$rbac" = "true" ] && ok "key vault uses the Azure RBAC permission model" \
                        || bad "key vault uses access policies (should be Azure RBAC)"
  days=$(az keyvault show --name "$KV" --query properties.softDeleteRetentionInDays -o tsv)
  ok "soft delete retention: $days days"
else
  bad "key vault $KV not found"
fi

# 6. Role assignments: right role, right scope, nothing extra -------------------
has_role() {   # <assignee> <role> <scope>
  local n
  n=$(az role assignment list --assignee "$1" --role "$2" --scope "$3" --query "length(@)" -o tsv 2>/dev/null)
  [ -n "$n" ] && [ "$n" != "0" ]
}
if [ -n "${kv_id:-}" ]; then
  me=$(az ad signed-in-user show --query id -o tsv 2>/dev/null)
  if [ -n "$me" ] && has_role "$me" "Key Vault Secrets Officer" "$kv_id"; then
    ok "you have Key Vault Secrets Officer on the vault"
  else
    bad "you don't have Key Vault Secrets Officer on the vault"
  fi
  if [ -n "$uami_pid" ]; then
    has_role "$uami_pid" "Key Vault Secrets User" "$kv_id" \
      && ok "$UAMI has Key Vault Secrets User on the vault" \
      || bad "$UAMI is missing Key Vault Secrets User on the vault"
    # Least privilege: the identity should have NO other role anywhere yet.
    total=$(az role assignment list --assignee "$uami_pid" --all --query "length(@)" -o tsv)
    if [ "$total" = "1" ]; then
      ok "$UAMI has exactly 1 role assignment (least privilege)"
    else
      note "$UAMI has $total role assignments: review them with: az role assignment list --assignee $uami_pid --all -o table"
    fi
  fi
fi

# 7. Secrets: exist, enabled, and readable by you (length only) ---------------
for name in "$SECRET_PG_ADMIN" "$SECRET_SQL_ADMIN"; do
  len=$(az keyvault secret show --vault-name "$KV" --name "$name" --query "length(value)" -o tsv 2>/dev/null)
  if [ -n "$len" ]; then
    ok "secret $name exists and is readable ($len characters, value not shown)"
  else
    bad "secret $name missing, or you can't read it yet (role may still be applying)"
  fi
done

echo
echo "Result: $pass passed, $warn warnings, $fail failed"
[ "$fail" -eq 0 ] && echo "Module 2 foundation looks good." || echo "Fix the FAIL lines, then run this again."
