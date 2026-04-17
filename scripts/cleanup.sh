#!/usr/bin/env bash
# =============================================================================
# cleanup.sh — Delete ALL project resources (saves Azure credits)
# WARNING: This permanently deletes the resource group and everything in it.
# =============================================================================
set -euo pipefail
source "$(cd "$(dirname "$0")" && pwd)/config.sh"
check_az

echo -e "${RED}${BOLD}"
echo "╔══════════════════════════════════════════════════════════╗"
echo "║   WARNING: This will DELETE all Azure resources!         ║"
echo "║   Resource Group: $RG"
echo "╚══════════════════════════════════════════════════════════╝"
echo -e "${NC}"

read -rp "Type the resource group name to confirm deletion: " CONFIRM
if [[ "$CONFIRM" != "$RG" ]]; then
  log_warn "Confirmation mismatch. Aborting."
  exit 1
fi

log_info "Deleting resource group $RG ..."
az group delete --name "$RG" --yes --no-wait
log_ok "Deletion initiated. Takes ~5 minutes to complete."
log_info "Monitor at: portal.azure.com → Resource Groups → $RG"
