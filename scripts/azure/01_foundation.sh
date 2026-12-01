#!/usr/bin/env bash
# =============================================================================
# Module 2: Azure foundations and security
#
# Creates (or checks, if they already exist):
#   1. Resource group rg-fintrust-dev with tags
#   2. Resource provider registrations the whole project needs
#   3. User-assigned managed identity id-fintrust-dev-pipelines
#   4. Key Vault kv-fintrust-dev-<initials> using Azure RBAC (not access policies)
#   5. Role assignments (least privilege, scoped to the vault only):
#        you                        -> Key Vault Secrets Officer
#        id-fintrust-dev-pipelines  -> Key Vault Secrets User
#   6. Two generated admin passwords stored as secrets (values never printed)
#
# Safe to re-run: every step checks first. Existing secrets are NEVER replaced,
# because later modules create servers with them.
#
# Run from the repository root in Azure Cloud Shell (Bash):
#   bash scripts/azure/01_foundation.sh
# Skip the confirmation question with:  CONFIRM=yes bash scripts/azure/01_foundation.sh
# =============================================================================
set -euo pipefail
# shellcheck source=scripts/azure/config.sh
source "$(dirname "$0")/config.sh"

step() { printf '\n=== %s ===\n' "$1"; }

# -----------------------------------------------------------------------------
step "0. Which subscription am I in?"
# -----------------------------------------------------------------------------
az account show --query "{subscription:name, state:state, user:user.type}" -o table
SUB_ID=$(az account show --query id -o tsv)

echo
echo "Resource group : $RG ($LOCATION)"
echo "Key Vault      : $KV"
echo "Identity       : $UAMI"
if [ "${CONFIRM:-}" != "yes" ]; then
  read -r -p "Create these in the subscription shown above? (yes/no) " answer
  [ "$answer" = "yes" ] || { echo "Stopped. Nothing was created."; exit 1; }
fi

# -----------------------------------------------------------------------------
step "1. Resource group + tags"
# -----------------------------------------------------------------------------
if [ "$(az group exists --name "$RG")" = "true" ]; then
  echo "exists : $RG"
else
  az group create --name "$RG" --location "$LOCATION" --tags "${TAGS[@]}" -o none
  echo "created: $RG"
fi
# Re-apply tags so they're always correct, even if someone edited them.
az group update --name "$RG" --tags "${TAGS[@]}" -o none
az group show --name "$RG" --query "{name:name, location:location, tags:tags}" -o jsonc

# -----------------------------------------------------------------------------
step "2. Resource providers"
# -----------------------------------------------------------------------------
# A new subscription can't create a resource type until its provider is
# registered (error: MissingSubscriptionRegistration). Register everything the
# project uses now. The two needed by this script are waited for.
PROVIDERS=(
  Microsoft.KeyVault Microsoft.ManagedIdentity Microsoft.Storage Microsoft.Synapse
  Microsoft.DBforPostgreSQL Microsoft.Sql Microsoft.DocumentDB Microsoft.Web
  Microsoft.EventGrid Microsoft.Insights Microsoft.OperationalInsights
)
for ns in "${PROVIDERS[@]}"; do
  state=$(az provider show --namespace "$ns" --query registrationState -o tsv 2>/dev/null || echo "NotRegistered")
  if [ "$state" = "Registered" ]; then
    echo "Registered  : $ns"
  else
    az provider register --namespace "$ns" -o none
    echo "Registering : $ns (finishes in the background)"
  fi
done
for ns in Microsoft.KeyVault Microsoft.ManagedIdentity; do
  az provider register --namespace "$ns" --wait -o none
done

# -----------------------------------------------------------------------------
step "3. User-assigned managed identity"
# -----------------------------------------------------------------------------
if az identity show --resource-group "$RG" --name "$UAMI" -o none 2>/dev/null; then
  echo "exists : $UAMI"
else
  az identity create --resource-group "$RG" --name "$UAMI" --location "$LOCATION" \
    --tags "${TAGS[@]}" -o none
  echo "created: $UAMI"
fi
UAMI_PRINCIPAL_ID=$(az identity show --resource-group "$RG" --name "$UAMI" --query principalId -o tsv)

# -----------------------------------------------------------------------------
step "4. Key Vault (Azure RBAC permission model)"
# -----------------------------------------------------------------------------
if az keyvault show --name "$KV" --resource-group "$RG" -o none 2>/dev/null; then
  echo "exists : $KV"
else
  # A deleted vault keeps its name reserved during soft-delete retention.
  deleted=$(az keyvault list-deleted --resource-type vault --query "[?name=='$KV'] | length(@)" -o tsv)
  if [ "$deleted" != "0" ]; then
    echo "A soft-deleted vault called $KV exists. Either recover it:"
    echo "    az keyvault recover --name $KV"
    echo "or purge it (permanent), then re-run this script:"
    echo "    az keyvault purge --name $KV"
    exit 1
  fi
  az keyvault create --name "$KV" --resource-group "$RG" --location "$LOCATION" \
    --sku standard \
    --enable-rbac-authorization true \
    --retention-days 7 \
    --tags "${TAGS[@]}" -o none
  echo "created: $KV"
fi
KV_ID=$(az keyvault show --name "$KV" --resource-group "$RG" --query id -o tsv)
az keyvault show --name "$KV" --resource-group "$RG" -o table \
  --query "{name:name, rbacAuthorization:properties.enableRbacAuthorization, softDeleteDays:properties.softDeleteRetentionInDays, purgeProtection:properties.enablePurgeProtection}"

# -----------------------------------------------------------------------------
step "5. Role assignments (scope: this Key Vault only)"
# -----------------------------------------------------------------------------
ME_ID=$(az ad signed-in-user show --query id -o tsv)

assign_role() {   # <principal object id> <User|ServicePrincipal> <role name> <scope> <label>
  local count
  count=$(az role assignment list --assignee "$1" --role "$3" --scope "$4" --query "length(@)" -o tsv)
  if [ "$count" = "0" ]; then
    # --assignee-object-id + --assignee-principal-type skip the directory lookup,
    # which avoids "PrincipalNotFound" right after an identity is created.
    az role assignment create --assignee-object-id "$1" --assignee-principal-type "$2" \
      --role "$3" --scope "$4" -o none
    echo "assigned: $3 -> $5"
  else
    echo "exists  : $3 -> $5"
  fi
}
assign_role "$ME_ID"             User             "Key Vault Secrets Officer" "$KV_ID" "you"
assign_role "$UAMI_PRINCIPAL_ID" ServicePrincipal "Key Vault Secrets User"    "$KV_ID" "$UAMI"

# -----------------------------------------------------------------------------
step "6. Secrets (generated here, never printed, never saved in the repo)"
# -----------------------------------------------------------------------------
# 24 random characters with upper, lower, digit and a URL-safe symbol.
# Accepted by both PostgreSQL Flexible Server and Azure SQL password rules.
generate_password() {
  python3 - <<'PY'
import secrets, string, sys
alphabet = string.ascii_letters + string.digits + "-_.~"
while True:
    p = "".join(secrets.choice(alphabet) for _ in range(24))
    if (any(c.islower() for c in p) and any(c.isupper() for c in p)
            and any(c.isdigit() for c in p) and any(c in "-_.~" for c in p)):
        sys.stdout.write(p)
        break
PY
}

store_secret_if_missing() {   # <secret name>
  local name=$1 tries=0 tmp
  if az keyvault secret show --vault-name "$KV" --name "$name" --query id -o none 2>/dev/null; then
    echo "exists : $name (left unchanged)"
    return
  fi
  # Write the value to a private temp file and pass --file, so the password
  # never appears on screen, in shell history or in the process list.
  tmp=$(mktemp); chmod 600 "$tmp"
  generate_password > "$tmp"
  # A new role assignment can take a few minutes to apply. Retry patiently.
  until az keyvault secret set --vault-name "$KV" --name "$name" --file "$tmp" --encoding utf-8 \
          --content-type "password" --tags module=02 -o none 2>/dev/null; do
    tries=$((tries + 1))
    if [ "$tries" -ge 10 ]; then
      rm -f "$tmp"
      echo "Could not write $name yet. Wait 5 minutes and run the script again."
      exit 1
    fi
    echo "  waiting for your Key Vault role to take effect ($tries/10)..."
    sleep 30
  done
  rm -f "$tmp"
  echo "created: $name (value not shown)"
}
store_secret_if_missing "$SECRET_PG_ADMIN"
store_secret_if_missing "$SECRET_SQL_ADMIN"

# -----------------------------------------------------------------------------
step "Done: secret NAMES in the vault (values are never listed)"
# -----------------------------------------------------------------------------
az keyvault secret list --vault-name "$KV" \
  --query "[].{name:name, enabled:attributes.enabled, contentType:contentType}" -o table

echo
echo "Next: run   bash scripts/azure/02_verify_foundation.sh"
echo "Subscription id used: ${SUB_ID:0:8}... (only the first 8 characters shown)"
