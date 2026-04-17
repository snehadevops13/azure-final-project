#!/usr/bin/env bash
# =============================================================================
# deploy-task4.sh — Deploy Task IV: ZRS Storage, GRS Storage, File Share,
#                   SAS Token, RBAC Assignment
# Can run independently (no VNet dependency)
# =============================================================================
set -euo pipefail
source "$(cd "$(dirname "$0")" && pwd)/config.sh"

log_section "Task IV — ZRS Storage, GRS Storage & File Share"
check_az

# ── Make sure RG exists ───────────────────────────────────────────────────────
az group create --name "$RG" --location "$LOCATION" --output none 2>/dev/null || true

# ── Build parameters ──────────────────────────────────────────────────────────
PARAMS="locationEastUS=$LOCATION locationEastUS2=$LOCATION2 fileShareName=$FILE_SHARE containerName=$BLOB_CONTAINER"
[[ -n "$ZRS_ACCOUNT" ]] && PARAMS="$PARAMS storageEastUSName=$ZRS_ACCOUNT"
[[ -n "$GRS_ACCOUNT" ]] && PARAMS="$PARAMS storageEastUS2Name=$GRS_ACCOUNT"

# ── Deploy ARM Template ────────────────────────────────────────────────────────
log_info "Deploying task4-storage.json..."
az deployment group create \
  --resource-group "$RG" \
  --template-file  "$TEMPLATES_DIR/task4-storage.json" \
  --name           "Task4-Storage" \
  --parameters     $PARAMS \
  --output none
log_ok "Storage deployment complete."

# ── Capture account names from outputs ────────────────────────────────────────
ZRS=$(az deployment group show -g "$RG" --name "Task4-Storage" \
  --query "properties.outputs.zrsAccountName.value" -o tsv)
GRS=$(az deployment group show -g "$RG" --name "Task4-Storage" \
  --query "properties.outputs.grsAccountName.value" -o tsv)
UNC=$(az deployment group show -g "$RG" --name "Task4-Storage" \
  --query "properties.outputs.fileShareUNC.value" -o tsv)

log_info "ZRS account: $ZRS"
log_info "GRS account: $GRS"
log_info "File share UNC: $UNC"

# ── Verification ──────────────────────────────────────────────────────────────
log_section "Verification — ZRS Storage (Standard_ZRS)"
az storage account show -g "$RG" -n "$ZRS" \
  --query "{Name:name, SKU:sku.name, Location:primaryLocation, State:statusOfPrimary}" \
  -o table

log_section "Verification — GRS Storage (Standard_GRS)"
az storage account show -g "$RG" -n "$GRS" \
  --query "{Name:name, SKU:sku.name, Location:primaryLocation, Secondary:secondaryLocation}" \
  -o table

log_section "Verification — File Share"
GRS_KEY=$(az storage account keys list -g "$RG" --account-name "$GRS" \
  --query "[0].value" -o tsv)
az storage share list --account-name "$GRS" --account-key "$GRS_KEY" \
  --query "[].{Name:name, Quota:properties.quota, Protocol:protocols[0]}" -o table

# ── Generate SAS Token for ZRS blob ──────────────────────────────────────────
log_section "SAS Token Generation"
EXPIRY=$(date -u -v+90d +'%Y-%m-%dT%H:%MZ' 2>/dev/null || date -u -d "+90 days" +'%Y-%m-%dT%H:%MZ')
SAS=$(az storage account generate-sas \
  --account-name "$ZRS" \
  --expiry "$EXPIRY" \
  --permissions acdlrwu \
  --resource-types co \
  --services b \
  --https-only \
  -o tsv)
log_ok "SAS token generated (valid until $EXPIRY)"
echo "SAS Token: $SAS" | head -c 120
echo "..."

# Save SAS token to file for reference
echo "SAS_TOKEN=$SAS" > "$PROJECT_ROOT/docs/sas-token.txt"
echo "ZRS_ACCOUNT=$ZRS" >> "$PROJECT_ROOT/docs/sas-token.txt"
echo "EXPIRY=$EXPIRY"   >> "$PROJECT_ROOT/docs/sas-token.txt"
log_ok "SAS token saved to docs/sas-token.txt"

# ── RBAC: Storage Blob Data Contributor ──────────────────────────────────────
log_section "RBAC Assignment — Storage Blob Data Contributor"
CURRENT_USER=$(az ad signed-in-user show --query userPrincipalName -o tsv 2>/dev/null || echo "")
if [[ -n "$CURRENT_USER" ]]; then
  ZRS_ID=$(az storage account show -g "$RG" -n "$ZRS" --query id -o tsv)
  az role assignment create \
    --assignee "$CURRENT_USER" \
    --role "Storage Blob Data Contributor" \
    --scope "$ZRS_ID" \
    --output none 2>/dev/null && log_ok "RBAC assigned to $CURRENT_USER" || \
    log_warn "RBAC may already exist or requires Owner role on subscription"
else
  log_warn "Could not determine current user — assign RBAC manually in portal"
fi

# ── Upload test blob ──────────────────────────────────────────────────────────
log_section "Test Blob Upload"
ZRS_KEY=$(az storage account keys list -g "$RG" --account-name "$ZRS" \
  --query "[0].value" -o tsv)
echo "AzureProject Upload Test - $(date)" > /tmp/test-upload.txt
az storage blob upload \
  --account-name "$ZRS" \
  --account-key  "$ZRS_KEY" \
  --container-name "$BLOB_CONTAINER" \
  --name "test-upload.txt" \
  --file /tmp/test-upload.txt \
  --output none
log_ok "Test blob uploaded to $ZRS/$BLOB_CONTAINER/test-upload.txt"

log_ok "Task IV complete! Take screenshots now (see azure-infra-project.html → Task IV Test & Screenshot Guide)"
