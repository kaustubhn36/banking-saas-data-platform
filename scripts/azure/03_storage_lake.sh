#!/usr/bin/env bash
# =============================================================================
# Module 3: ADLS Gen2 data lake
#
# Creates (or checks, if they already exist):
#   1. Storage account stfintrustdev<initials> with the hierarchical namespace
#      (that's what makes it "ADLS Gen2"), TLS 1.2, no public blob access
#   2. Soft delete for blobs and containers (7 days)
#   3. One container per lake layer: landing, bronze, silver, gold, rejected
#   4. Role assignments on the storage account:
#        you                         -> Storage Blob Data Owner   (data + ACL admin)
#        id-fintrust-dev-pipelines   -> Storage Blob Data Contributor
#   5. id-fintrust-dev-t001-reader: an identity with NO role, used in the lab
#      to show folder-level ACLs for one tenant
#   6. A lifecycle policy (scripts/azure/lifecycle-policy.json)
#   7. Uploads the 9 ledger files + tenants.csv into landing/, in
#      tenant-partitioned folders:
#        landing/ledger/tenant_id=T001/year=2026/month=01/transactions_T001_2026-01.csv
#
# Safe to re-run. Run from the repository root in Azure Cloud Shell (Bash):
#   bash scripts/azure/03_storage_lake.sh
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
if [ "$(az group exists --name "$RG")" != "true" ]; then
  echo "Resource group $RG not found. Do Module 2 first (01_foundation.sh)."
  exit 1
fi
echo "Storage account: $STORAGE   Region: $LOCATION"
if [ "${CONFIRM:-}" != "yes" ]; then
  read -r -p "Continue? (yes/no) " answer
  [ "$answer" = "yes" ] || { echo "Stopped. Nothing was created."; exit 1; }
fi

# -----------------------------------------------------------------------------
step "1. Storage account (ADLS Gen2)"
# -----------------------------------------------------------------------------
if az storage account show --name "$STORAGE" --resource-group "$RG" -o none 2>/dev/null; then
  echo "exists : $STORAGE"
else
  available=$(az storage account check-name --name "$STORAGE" --query nameAvailable -o tsv)
  if [ "$available" != "true" ]; then
    echo "The name $STORAGE is taken by someone else (names are global)."
    echo "Edit the STORAGE line in scripts/azure/config.sh, e.g. STORAGE=\"\${STORAGE:-${STORAGE}7}\","
    echo "commit it, and run this script again."
    exit 1
  fi
  az storage account create --name "$STORAGE" --resource-group "$RG" --location "$LOCATION" \
    --kind StorageV2 --sku Standard_LRS --access-tier Hot \
    --enable-hierarchical-namespace true \
    --min-tls-version TLS1_2 --https-only true \
    --allow-blob-public-access false \
    --tags "${TAGS[@]}" -o none
  echo "created: $STORAGE"
fi
STORAGE_ID=$(az storage account show --name "$STORAGE" --resource-group "$RG" --query id -o tsv)
az storage account show --name "$STORAGE" --resource-group "$RG" -o table \
  --query "{name:name, hns:isHnsEnabled, sku:sku.name, tls:minimumTlsVersion, publicBlobAccess:allowBlobPublicAccess}"

# -----------------------------------------------------------------------------
step "2. Soft delete (blobs and containers, 7 days)"
# -----------------------------------------------------------------------------
az storage account blob-service-properties update --account-name "$STORAGE" --resource-group "$RG" \
  --enable-delete-retention true --delete-retention-days 7 \
  --enable-container-delete-retention true --container-delete-retention-days 7 -o none
echo "soft delete: on (7 days)"

# -----------------------------------------------------------------------------
step "3. Containers, one per lake layer"
# -----------------------------------------------------------------------------
# container-rm works through Azure Resource Manager (control plane), so it
# doesn't wait for your data-plane role to apply.
for c in "${LAKE_CONTAINERS[@]}"; do
  if [ "$(az storage container-rm exists --storage-account "$STORAGE" --resource-group "$RG" --name "$c" --query exists -o tsv)" = "true" ]; then
    echo "exists : $c"
  else
    az storage container-rm create --storage-account "$STORAGE" --resource-group "$RG" \
      --name "$c" --public-access off -o none
    echo "created: $c"
  fi
done

# -----------------------------------------------------------------------------
step "4. Identities and role assignments (scope: this storage account)"
# -----------------------------------------------------------------------------
ME_ID=$(az ad signed-in-user show --query id -o tsv)
UAMI_PRINCIPAL_ID=$(az identity show --resource-group "$RG" --name "$UAMI" --query principalId -o tsv)

if az identity show --resource-group "$RG" --name "$UAMI_T001_READER" -o none 2>/dev/null; then
  echo "exists : $UAMI_T001_READER"
else
  az identity create --resource-group "$RG" --name "$UAMI_T001_READER" --location "$LOCATION" \
    --tags "${TAGS[@]}" -o none
  echo "created: $UAMI_T001_READER (no role on purpose: access will come from ACLs)"
fi

assign_role() {   # <principal object id> <User|ServicePrincipal> <role> <scope> <label>
  local count
  count=$(az role assignment list --assignee "$1" --role "$3" --scope "$4" --query "length(@)" -o tsv)
  if [ "$count" = "0" ]; then
    az role assignment create --assignee-object-id "$1" --assignee-principal-type "$2" \
      --role "$3" --scope "$4" -o none
    echo "assigned: $3 -> $5"
  else
    echo "exists  : $3 -> $5"
  fi
}
assign_role "$ME_ID"             User             "Storage Blob Data Owner"       "$STORAGE_ID" "you"
assign_role "$UAMI_PRINCIPAL_ID" ServicePrincipal "Storage Blob Data Contributor" "$STORAGE_ID" "$UAMI"

# -----------------------------------------------------------------------------
step "5. Lifecycle policy (cost control)"
# -----------------------------------------------------------------------------
az storage account management-policy create --account-name "$STORAGE" --resource-group "$RG" \
  --policy "@${REPO_ROOT}/scripts/azure/lifecycle-policy.json" -o none
echo "rules: landing -> cool after 30 days, delete after 180 · rejected -> delete after 90"

# -----------------------------------------------------------------------------
step "6. Upload ledger files into landing/ (tenant-partitioned folders)"
# -----------------------------------------------------------------------------
upload() {   # <local file> <path inside the landing container>
  local tries=0
  until az storage blob upload --account-name "$STORAGE" --auth-mode login \
          --container-name landing --name "$2" --file "$1" --overwrite true -o none 2>/dev/null; do
    tries=$((tries + 1))
    if [ "$tries" -ge 10 ]; then
      echo "Could not upload yet. Wait 5 minutes for your storage role to apply, then re-run."
      exit 1
    fi
    echo "  waiting for your storage role to take effect ($tries/10)..."
    sleep 30
  done
  echo "uploaded: landing/$2"
}

for f in "$REPO_ROOT"/datasets/files/transactions/transactions_T*_2026-*.csv; do
  name=$(basename "$f")                                   # transactions_T001_2026-01.csv
  if [[ $name =~ ^transactions_(T[0-9]{3})_([0-9]{4})-([0-9]{2})\.csv$ ]]; then
    tenant=${BASH_REMATCH[1]}; year=${BASH_REMATCH[2]}; month=${BASH_REMATCH[3]}
    upload "$f" "ledger/tenant_id=${tenant}/year=${year}/month=${month}/${name}"
  fi
done
upload "$REPO_ROOT/datasets/tenants.csv" "reference/tenants/tenants.csv"

# -----------------------------------------------------------------------------
step "Done: what's in landing/"
# -----------------------------------------------------------------------------
az storage fs file list --file-system landing --account-name "$STORAGE" --auth-mode login \
  --query "[?!isDirectory].{path:name, bytes:contentLength}" -o table

echo
echo "For the ACL step in the lab, the reader identity is: $UAMI_T001_READER"
echo "Next: do lab step 6 (folder ACLs), then run  bash scripts/azure/04_verify_storage.sh"
