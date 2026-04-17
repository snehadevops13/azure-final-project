#!/usr/bin/env bash
# =============================================================================
# deploy-task3.sh — Deploy Task III: NSGs, Azure Firewall, VPN Gateway, Routes
# Prerequisites: Task I (VNets) must be deployed
# NOTE: Azure Firewall + VPN Gateways take ~30-45 minutes total
# =============================================================================
set -euo pipefail
source "$(cd "$(dirname "$0")" && pwd)/config.sh"

log_section "Task III — NSGs, Firewall, VPN Gateway & Route Tables"
check_az

# ── Prerequisite check ───────────────────────────────────────────────────────
log_info "Checking Task I prerequisite (VNets)..."
if ! az network vnet show -g "$RG" -n "$VNET1" &>/dev/null; then
  log_error "EastUS-VNet not found. Run deploy-task1.sh first."
  exit 1
fi
log_ok "VNets found."

# ── Pre-flight: delete non-zonal GW PIPs (VpnGw1AZ requires zonal PIPs) ───────
for PIP_NAME in "EastUS-GW-PIP" "EastUS2-GW-PIP"; do
  ZONES=$(az network public-ip show -g "$RG" -n "$PIP_NAME" \
    --query "zones" -o tsv 2>/dev/null || true)
  if az network public-ip show -g "$RG" -n "$PIP_NAME" &>/dev/null && [[ -z "$ZONES" ]]; then
    log_warn "$PIP_NAME exists without zones — deleting so ARM can recreate it as zonal..."
    az network public-ip delete -g "$RG" -n "$PIP_NAME"
    log_ok "$PIP_NAME deleted."
  fi
done

# ── Deploy ARM Template ────────────────────────────────────────────────────────
log_warn "Azure Firewall + VPN Gateways take 30-45 minutes. Starting deployment..."
az deployment group create \
  --resource-group "$RG" \
  --template-file  "$TEMPLATES_DIR/task3-security.json" \
  --name           "Task3-Security" \
  --parameters     locationEastUS="$LOCATION" \
                   locationEastUS2="$LOCATION2" \
                   eastusVNetName="$VNET1" \
                   eastus2VNetName="$VNET2" \
  --output none &

DEPLOY_PID=$!
log_info "Deployment running in background (PID $DEPLOY_PID). Polling every 60s..."
while kill -0 "$DEPLOY_PID" 2>/dev/null; do
  STATE=$(az deployment group show \
    --name "Task3-Security" -g "$RG" \
    --query properties.provisioningState -o tsv 2>/dev/null || echo "Pending")
  echo "  ... $STATE ($(date +%H:%M:%S))"
  sleep 60
done
wait "$DEPLOY_PID"

STATE=$(az deployment group show \
  --name "Task3-Security" -g "$RG" \
  --query properties.provisioningState -o tsv)
[[ "$STATE" == "Succeeded" ]] || { log_error "Deployment failed. State: $STATE"; exit 1; }
log_ok "Deployment $STATE"

# ── Verification ──────────────────────────────────────────────────────────────
log_section "Verification — NSG Rules (EastUS-NSG)"
az network nsg rule list -g "$RG" --nsg-name "$NSG1" \
  --query "[].{Priority:priority, Name:name, Direction:direction, Port:destinationPortRange, Action:access}" \
  -o table

log_section "Verification — NSG Association"
az network vnet subnet show -g "$RG" --vnet-name "$VNET1" --name WebSubnet \
  --query "{Subnet:name, NSG:networkSecurityGroup.id}" -o json

log_section "Verification — Azure Firewall"
FW_STATE=$(az network firewall show -g "$RG" -n "$FW_NAME" \
  --query "{State:provisioningState, PrivateIP:ipConfigurations[0].privateIPAddress}" \
  -o json 2>/dev/null || echo '{"State":"NotFound"}')
echo "$FW_STATE"

log_section "Verification — VPN Gateways"
az network vnet-gateway list -g "$RG" \
  --query "[].{Name:name, State:provisioningState, Type:gatewayType, VpnType:vpnType}" \
  -o table

log_section "Verification — VPN Connection"
az network vpn-connection list -g "$RG" \
  --query "[].{Name:name, Status:connectionStatus, Type:connectionType}" \
  -o table 2>/dev/null || log_warn "VPN connection may still be establishing"

log_section "Verification — Route Table"
az network route-table route list -g "$RG" --route-table-name "WebSubnet-RT" \
  --query "[].{Name:name, Prefix:addressPrefix, NextHop:nextHopType, NextHopIP:nextHopIpAddress}" \
  -o table

log_ok "Task III complete! Take screenshots now (see azure-infra-project.html → Task III Test & Screenshot Guide)"
