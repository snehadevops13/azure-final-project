#!/usr/bin/env bash
# =============================================================================
# deploy-task1.sh — Deploy Task I: Virtual Networks, Subnets, VNet Peering
# =============================================================================
set -euo pipefail
source "$(cd "$(dirname "$0")" && pwd)/config.sh"

log_section "Task I — VNets, Subnets & Peering"
check_az

# ── 1. Create Resource Group ──────────────────────────────────────────────────
log_info "Creating resource group '$RG' in $LOCATION..."
az group create --name "$RG" --location "$LOCATION" --output none
log_ok "Resource group ready."

# ── 2. Deploy ARM Template ────────────────────────────────────────────────────
log_info "Deploying task1-vnets.json..."
az deployment group create \
  --resource-group "$RG" \
  --template-file  "$TEMPLATES_DIR/task1-vnets.json" \
  --name           "Task1-VNets" \
  --parameters     eastusVNetName="$VNET1" \
                   eastus2VNetName="$VNET2" \
                   locationEastUS="$LOCATION" \
                   locationEastUS2="$LOCATION2" \
  --output none
log_ok "Deployment submitted."

# ── 3. Wait for completion ─────────────────────────────────────────────────────
log_info "Waiting for deployment to finish..."
az deployment group wait \
  --name "Task1-VNets" \
  --resource-group "$RG" \
  --created 2>/dev/null || true

STATE=$(az deployment group show \
  --name "Task1-VNets" -g "$RG" \
  --query properties.provisioningState -o tsv)
log_ok "Deployment state: $STATE"

# ── 4. Verify VNets ───────────────────────────────────────────────────────────
log_section "Verification — VNets"
az network vnet list -g "$RG" \
  --query "[].{Name:name, Location:location, CIDR:addressSpace.addressPrefixes[0]}" \
  -o table

# ── 5. Verify Peerings ───────────────────────────────────────────────────────
log_section "Verification — Peering Status"
echo "EastUS-VNet peerings:"
az network vnet peering list -g "$RG" --vnet-name "$VNET1" \
  --query "[].{Name:name, State:peeringState, Remote:remoteVirtualNetwork.id}" -o table

echo ""
echo "EastUS2-VNet peerings:"
az network vnet peering list -g "$RG" --vnet-name "$VNET2" \
  --query "[].{Name:name, State:peeringState, Remote:remoteVirtualNetwork.id}" -o table

# ── 6. Verify Subnets ─────────────────────────────────────────────────────────
log_section "Verification — Subnets"
echo "$VNET1 subnets:"
az network vnet subnet list -g "$RG" --vnet-name "$VNET1" \
  --query "[].{Subnet:name, CIDR:addressPrefix}" -o table

echo ""
echo "$VNET2 subnets:"
az network vnet subnet list -g "$RG" --vnet-name "$VNET2" \
  --query "[].{Subnet:name, CIDR:addressPrefix}" -o table

log_ok "Task I complete! Take screenshots now (see azure-infra-project.html → Task I Test & Screenshot Guide)"
