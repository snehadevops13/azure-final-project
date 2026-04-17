#!/usr/bin/env bash
# =============================================================================
# deploy-task2.sh — Deploy Task II: Availability Set, VMs (w1, w2, WS11), LB
# Prerequisites: Task I (VNets) must be deployed
# =============================================================================
set -euo pipefail
source "$(cd "$(dirname "$0")" && pwd)/config.sh"

log_section "Task II — Availability Set, VMs & Load Balancer"
check_az

# ── Prerequisite check ───────────────────────────────────────────────────────
log_info "Checking Task I prerequisite (VNets)..."
if ! az network vnet show -g "$RG" -n "$VNET1" &>/dev/null; then
  log_error "EastUS-VNet not found. Run deploy-task1.sh first."
  exit 1
fi
log_ok "VNets found."

# ── Password validation ───────────────────────────────────────────────────────
if [[ "${ADMIN_PASS}" == "AzureP@ssw0rd2024!" ]]; then
  log_warn "Using default password. Consider changing ADMIN_PASS in config.sh"
fi

# ── Deploy ARM Template ────────────────────────────────────────────────────────
log_info "Deploying task2-vms.json (this takes ~10-15 minutes for Windows VMs)..."
az deployment group create \
  --resource-group "$RG" \
  --template-file  "$TEMPLATES_DIR/task2-vms.json" \
  --name           "Task2-VMs" \
  --parameters     adminUsername="$ADMIN_USER" \
                   adminPassword="$ADMIN_PASS" \
                   location="$LOCATION" \
                   location2="$LOCATION2" \
                   eastusVNetName="$VNET1" \
                   eastus2VNetName="$VNET2" \
  --output none &

DEPLOY_PID=$!
log_info "Deployment running in background (PID $DEPLOY_PID). Polling every 30s..."
while kill -0 "$DEPLOY_PID" 2>/dev/null; do
  STATE=$(az deployment group show \
    --name "Task2-VMs" -g "$RG" \
    --query properties.provisioningState -o tsv 2>/dev/null || echo "Pending")
  echo "  ... $STATE ($(date +%H:%M:%S))"
  sleep 30
done
wait "$DEPLOY_PID"

STATE=$(az deployment group show \
  --name "Task2-VMs" -g "$RG" \
  --query properties.provisioningState -o tsv)
[[ "$STATE" == "Succeeded" ]] || { log_error "Deployment failed. State: $STATE"; exit 1; }
log_ok "Deployment $STATE"

# ── Verification ──────────────────────────────────────────────────────────────
log_section "Verification — VMs"
az vm list -g "$RG" --show-details \
  --query "[].{Name:name, Status:powerState, Size:hardwareProfile.vmSize, Location:location}" \
  -o table

log_section "Verification — Availability Set"
az vm availability-set show -g "$RG" -n "WebServers-AvailSet" \
  --query "{Name:name, FaultDomains:platformFaultDomainCount, UpdateDomains:platformUpdateDomainCount, SKU:sku.name}" \
  -o json

log_section "Verification — Load Balancer"
LB_PIP_ADDR=$(az network public-ip show -g "$RG" -n "$LB_PIP" --query ipAddress -o tsv 2>/dev/null || echo "Not yet assigned")
log_info "LB Public IP: $LB_PIP_ADDR"

az network lb address-pool show -g "$RG" --lb-name "$LB_NAME" -n "WebServers-BackendPool" \
  --query "length(backendIPConfigurations)" -o tsv | xargs -I{} log_info "Backend pool member count: {}"

log_section "Outputs"
az deployment group show \
  --name "Task2-VMs" -g "$RG" \
  --query properties.outputs -o json

log_ok "Task II complete! Take screenshots now (see azure-infra-project.html → Task II Test & Screenshot Guide)"
