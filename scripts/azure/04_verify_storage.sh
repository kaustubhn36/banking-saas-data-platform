#!/usr/bin/env bash
# =============================================================================
# Module 3: verify the data lake. Read-only: changes nothing.
# Prints PASS / WARN / FAIL; safe to paste when you report back.
#
#   bash scripts/azure/04_verify_storage.sh
# =============================================================================
set -uo pipefail
# shellcheck source=scripts/azure/config.sh
source "$(dirname "$0")/config.sh"

pass=0; warn=0; fail=0
ok()   { printf 'PASS  %s\n' "$1"; pass=$((pass + 1)); }
note() { printf 'WARN  %s\n' "$1"; warn=$((warn + 1)); }
bad()  { printf 'FAIL  %s\n' "$1"; fail=$((fail + 1)); }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (found: ${2:-nothing}, expected: $3)"; fi; }

echo "Checking Module 3 data lake: $STORAGE"
echo

# 1. Account settings -----------------------------------------------------------
sa() { az storage account show --name "$STORAGE" --resource-group "$RG" --query "$1" -o tsv 2>/dev/null; }
storage_id=$(sa id)
if [ -z "$storage_id" ]; then
  bad "storage account $STORAGE not found in $RG"
  echo; echo "Result: $pass passed, $warn warnings, $fail failed"; exit 0
fi
ok "storage account $STORAGE exists"
check "hierarchical namespace (ADLS Gen2) enabled" "$(sa isHnsEnabled)" "true"
check "minimum TLS version" "$(sa minimumTlsVersion)" "TLS1_2"
check "public blob access disabled" "$(sa allowBlobPublicAccess)" "false"
check "HTTPS only" "$(sa enableHttpsTrafficOnly)" "true"
check "redundancy (cheapest, fine for dev)" "$(sa sku.name)" "Standard_LRS"

# 2. Data protection -------------------------------------------------------------
bsp() { az storage account blob-service-properties show --account-name "$STORAGE" --resource-group "$RG" --query "$1" -o tsv 2>/dev/null; }
check "blob soft delete" "$(bsp deleteRetentionPolicy.enabled)" "true"
check "container soft delete" "$(bsp containerDeleteRetentionPolicy.enabled)" "true"

# 3. Containers ---------------------------------------------------------------------
for c in "${LAKE_CONTAINERS[@]}"; do
  e=$(az storage container-rm exists --storage-account "$STORAGE" --resource-group "$RG" --name "$c" --query exists -o tsv 2>/dev/null)
  check "container $c" "$e" "true"
done

# 4. Lifecycle policy ------------------------------------------------------------------
rules=$(az storage account management-policy show --account-name "$STORAGE" --resource-group "$RG" --query "length(policy.rules)" -o tsv 2>/dev/null)
check "lifecycle policy rules" "$rules" "2"

# 5. Roles -----------------------------------------------------------------------------
count_roles() {   # <assignee> <role> <scope>
  az role assignment list --assignee "$1" --role "$2" --scope "$3" --query "length(@)" -o tsv 2>/dev/null
}
me=$(az ad signed-in-user show --query id -o tsv 2>/dev/null)
uami=$(az identity show --resource-group "$RG" --name "$UAMI" --query principalId -o tsv 2>/dev/null)
reader=$(az identity show --resource-group "$RG" --name "$UAMI_T001_READER" --query principalId -o tsv 2>/dev/null)
check "you: Storage Blob Data Owner on the account" "$(count_roles "$me" "Storage Blob Data Owner" "$storage_id")" "1"
check "$UAMI: Storage Blob Data Contributor on the account" "$(count_roles "$uami" "Storage Blob Data Contributor" "$storage_id")" "1"
if [ -n "$reader" ]; then
  ok "identity $UAMI_T001_READER exists"
  check "$UAMI_T001_READER has NO Azure role (access only via ACL)" \
    "$(az role assignment list --assignee "$reader" --all --query "length(@)" -o tsv)" "0"
else
  bad "identity $UAMI_T001_READER not found"
fi

# 6. Files in landing --------------------------------------------------------------------
files=$(az storage fs file list --file-system landing --account-name "$STORAGE" --auth-mode login \
          --query "length([?!isDirectory])" -o tsv 2>/dev/null)
check "files in landing/ (9 ledger + tenants.csv)" "$files" "10"
t001=$(az storage fs file list --file-system landing --path "ledger/tenant_id=T001" --account-name "$STORAGE" \
         --auth-mode login --query "length([?!isDirectory])" -o tsv 2>/dev/null)
check "ledger files under ledger/tenant_id=T001/" "$t001" "3"

# 7. Folder ACLs (lab step 6) --------------------------------------------------------------
acl() { az storage fs access show --file-system landing --path "$1" --account-name "$STORAGE" \
          --auth-mode login --query acl -o tsv 2>/dev/null; }
if [ -n "$reader" ]; then
  a1=$(acl "ledger/tenant_id=T001")
  if [[ $a1 == *"user:$reader:r-x"* ]]; then ok "ACL: reader can read tenant_id=T001"
  else bad "ACL: reader has no r-x on ledger/tenant_id=T001 (do lab step 6)"; fi
  a2=$(acl "ledger/tenant_id=T002")
  if [[ $a2 == *"$reader"* ]]; then bad "ACL: reader appears on tenant_id=T002: it must NOT"
  else ok "ACL: reader has no access to tenant_id=T002 (tenant isolation)"; fi
  a0=$(acl "ledger")
  if [[ $a0 == *"user:$reader:--x"* ]]; then ok "ACL: reader can traverse ledger/ (execute only)"
  else note "ACL: reader has no --x on ledger/ (needed to reach the T001 folder)"; fi
fi

echo
echo "Result: $pass passed, $warn warnings, $fail failed"
[ "$fail" -eq 0 ] && echo "Module 3 data lake looks good." || echo "Fix the FAIL lines, then run this again."
