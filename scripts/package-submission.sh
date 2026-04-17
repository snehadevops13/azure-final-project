#!/usr/bin/env bash
# =============================================================================
# package-submission.sh — Build the final submission ZIP
# Creates: AzureProject_Submission.zip on the Desktop
# =============================================================================
set -euo pipefail
source "$(cd "$(dirname "$0")" && pwd)/config.sh"
check_az

log_section "Building Submission Package"

SUBMISSION_DIR="$PROJECT_ROOT/submission"
mkdir -p "$SUBMISSION_DIR"

# ── Generate access-details.txt ───────────────────────────────────────────────
log_info "Generating access-details.txt..."
SUB_ID=$(az account show --query id -o tsv)
SUB_NAME=$(az account show --query name -o tsv)

LB_IP=$(az network public-ip show -g "$RG" -n "$LB_PIP" \
  --query ipAddress -o tsv 2>/dev/null || echo "N/A")
WS11_IP=$(az network public-ip show -g "$RG" -n "ws11-public-ip" \
  --query ipAddress -o tsv 2>/dev/null || echo "N/A")
FW_IP=$(az network firewall show -g "$RG" -n "$FW_NAME" \
  --query "ipConfigurations[0].properties.privateIPAddress" -o tsv 2>/dev/null || echo "N/A")

ZRS=$(az deployment group show -g "$RG" --name "Task4-Storage" \
  --query "properties.outputs.zrsAccountName.value" -o tsv 2>/dev/null || echo "N/A")
GRS=$(az deployment group show -g "$RG" --name "Task4-Storage" \
  --query "properties.outputs.grsAccountName.value" -o tsv 2>/dev/null || echo "N/A")

cat > "$SUBMISSION_DIR/access-details.txt" << EOF
Azure Final Project — Access Details
Generated: $(date)
=====================================================

SUBSCRIPTION
  ID:   $SUB_ID
  Name: $SUB_NAME

RESOURCE GROUP
  Name:     $RG
  Location: $LOCATION / $LOCATION2

TASK I — VIRTUAL NETWORKS
  EastUS-VNet:   10.1.0.0/16  (East US)
  EastUS2-VNet:  10.2.0.0/16  (East US 2)
  WebSubnet:     10.1.1.0/24
  AppSubnet:     10.1.2.0/24
  BackendSubnet: 10.2.1.0/24
  Peering: EastUS-VNet <-> EastUS2-VNet (Connected)

TASK II — COMPUTE
  Availability Set: WebServers-AvailSet (FD=2, UD=5)
  VM w1:  Standard_B2ms, WebSubnet, in AvailSet
  VM w2:  Standard_B2ms, WebSubnet, in AvailSet
  VM WS11: Standard_B2ms, BackendSubnet (East US 2)
  Load Balancer Public IP: $LB_IP
  WS11 Public IP: $WS11_IP
  Admin Username: $ADMIN_USER

TASK III — SECURITY
  EastUS-NSG:  Rules: Allow-HTTP(80), Allow-HTTPS(443), Allow-RDP-VNet, Deny-All
  EastUS2-NSG: Rules: Allow-from-EastUS-VNet, Deny-RDP-Internet
  Azure Firewall: $FW_NAME (Private IP: $FW_IP)
  Firewall blocks: facebook.com, twitter.com, instagram.com
  VPN Gateways: EastUS-GW <-> EastUS2-GW (VNet-to-VNet)
  Route Table: WebSubnet-RT → 0.0.0.0/0 via $FW_IP

TASK IV — STORAGE
  ZRS Account: $ZRS  (Standard_ZRS, East US)
  GRS Account: $GRS  (Standard_GRS, East US 2)
  File Share: ws11-share (100 GB, SMB)
  Blob Container: projectdata
  RBAC: Storage Blob Data Contributor on ZRS account

ARM TEMPLATES
  task1-vnets.json   — VNets, Subnets, Peering
  task2-vms.json     — AvailSet, LB, w1, w2, WS11
  task3-security.json — NSGs, Firewall, VPN, Routes
  task4-storage.json  — ZRS, GRS, File Share
EOF

log_ok "access-details.txt created"

# ── Copy ARM templates ────────────────────────────────────────────────────────
cp -r "$TEMPLATES_DIR" "$SUBMISSION_DIR/"
log_ok "ARM templates copied"

# ── Copy screenshots if they exist ────────────────────────────────────────────
SCREENSHOTS_DIR="$PROJECT_ROOT/screenshots"
if ls "$SCREENSHOTS_DIR"/*.png &>/dev/null; then
  cp "$SCREENSHOTS_DIR"/*.png "$SUBMISSION_DIR/"
  SS_COUNT=$(ls "$SCREENSHOTS_DIR"/*.png | wc -l | tr -d ' ')
  log_ok "$SS_COUNT screenshots included"
else
  log_warn "No screenshots found in screenshots/ — add them before submitting"
  mkdir -p "$SUBMISSION_DIR/screenshots"
fi

# ── ZIP ───────────────────────────────────────────────────────────────────────
ZIP_PATH="$HOME/Desktop/AzureProject_Submission.zip"
cd "$(dirname "$SUBMISSION_DIR")"
zip -r "$ZIP_PATH" "submission/" -x "*.DS_Store"
log_ok "Submission ZIP: $ZIP_PATH"
ls -lh "$ZIP_PATH"

# ── Checklist ─────────────────────────────────────────────────────────────────
log_section "Pre-Submission Checklist"
echo ""
echo "  Verify these files are in the ZIP:"
unzip -l "$ZIP_PATH" | grep -E "\.json|\.txt|\.png" | awk '{print "  ✓ "$NF}'
echo ""
log_ok "Run ./scripts/verify-all.sh to confirm all Azure resources pass before submitting."
