#!/usr/bin/env bash
# =============================================================================
# verify-all.sh — Run all verification tests across all 4 tasks
# Exit code 0 = all checks pass, 1 = one or more checks failed
# =============================================================================
set -uo pipefail
source "$(cd "$(dirname "$0")" && pwd)/config.sh"
check_az

PASS=0; FAIL=0

check() {
  local label="$1"; local cmd="$2"; local expected="$3"
  local result
  result=$(eval "$cmd" 2>/dev/null || echo "__FAILED__")
  if echo "$result" | grep -qi "$expected"; then
    echo -e "  ${GREEN}✓${NC} $label"
    (( PASS++ )) || true
  else
    echo -e "  ${RED}✗${NC} $label"
    echo -e "    Expected: $expected"
    echo -e "    Got:      $result"
    (( FAIL++ )) || true
  fi
}

# ═══ TASK I ═══════════════════════════════════════════════════════════════════
log_section "Task I — VNets & Peering"

check "EastUS-VNet exists (10.1.0.0/16)" \
  "az network vnet show -g '$RG' -n '$VNET1' --query addressSpace.addressPrefixes[0] -o tsv" \
  "10.1.0.0/16"

check "EastUS2-VNet exists (10.2.0.0/16)" \
  "az network vnet show -g '$RG' -n '$VNET2' --query addressSpace.addressPrefixes[0] -o tsv" \
  "10.2.0.0/16"

check "EastUS-VNet peering Connected" \
  "az network vnet peering list -g '$RG' --vnet-name '$VNET1' --query '[0].peeringState' -o tsv" \
  "Connected"

check "EastUS2-VNet peering Connected" \
  "az network vnet peering list -g '$RG' --vnet-name '$VNET2' --query '[0].peeringState' -o tsv" \
  "Connected"

check "WebSubnet exists (10.1.1.0/24)" \
  "az network vnet subnet show -g '$RG' --vnet-name '$VNET1' --name WebSubnet --query addressPrefix -o tsv" \
  "10.1.1.0/24"

check "BackendSubnet exists (10.2.1.0/24)" \
  "az network vnet subnet show -g '$RG' --vnet-name '$VNET2' --name BackendSubnet --query addressPrefix -o tsv" \
  "10.2.1.0/24"

# ═══ TASK II ══════════════════════════════════════════════════════════════════
log_section "Task II — VMs & Load Balancer"

check "VM w1 Running" \
  "az vm show -g '$RG' -n w1 --show-details --query powerState -o tsv" \
  "VM running"

check "VM w2 Running" \
  "az vm show -g '$RG' -n w2 --show-details --query powerState -o tsv" \
  "VM running"

check "VM WS11 Running" \
  "az vm show -g '$RG' -n WS11 --show-details --query powerState -o tsv" \
  "VM running"

check "Availability Set FaultDomains=2" \
  "az vm availability-set show -g '$RG' -n WebServers-AvailSet --query platformFaultDomainCount -o tsv" \
  "2"

check "Availability Set UpdateDomains=5" \
  "az vm availability-set show -g '$RG' -n WebServers-AvailSet --query platformUpdateDomainCount -o tsv" \
  "5"

check "LB backend pool has 2 members" \
  "az network lb address-pool show -g '$RG' --lb-name '$LB_NAME' -n WebServers-BackendPool --query 'length(backendIPConfigurations)' -o tsv" \
  "2"

check "LB rule port 80 exists" \
  "az network lb rule list -g '$RG' --lb-name '$LB_NAME' --query '[0].frontendPort' -o tsv" \
  "80"

# ═══ TASK III ═════════════════════════════════════════════════════════════════
log_section "Task III — NSGs, Firewall & VPN"

check "EastUS-NSG exists" \
  "az network nsg show -g '$RG' -n '$NSG1' --query name -o tsv" \
  "$NSG1"

check "NSG Allow-HTTP rule (port 80)" \
  "az network nsg rule show -g '$RG' --nsg-name '$NSG1' -n Allow-HTTP --query destinationPortRange -o tsv" \
  "80"

check "NSG Deny-All-Inbound rule" \
  "az network nsg rule show -g '$RG' --nsg-name '$NSG1' -n Deny-All-Inbound --query access -o tsv" \
  "Deny"

check "WebSubnet has NSG attached" \
  "az network vnet subnet show -g '$RG' --vnet-name '$VNET1' --name WebSubnet --query 'networkSecurityGroup.id' -o tsv" \
  "$NSG1"

check "Azure Firewall Succeeded" \
  "az network firewall show -g '$RG' -n '$FW_NAME' --query provisioningState -o tsv" \
  "Succeeded"

check "VPN Gateway EastUS-GW Succeeded" \
  "az network vnet-gateway show -g '$RG' -n '$VPN_GW1' --query provisioningState -o tsv" \
  "Succeeded"

check "VPN Connection Connected" \
  "az network vpn-connection show -g '$RG' -n 'VNet-to-VNet-Connection' --query 'connectionStatus' -o tsv" \
  "Connected"

check "Route table 0.0.0.0/0 → VirtualAppliance" \
  "az network route-table route list -g '$RG' --route-table-name WebSubnet-RT --query '[?addressPrefix==\`0.0.0.0/0\`].nextHopType' -o tsv" \
  "VirtualAppliance"

# ═══ TASK IV ══════════════════════════════════════════════════════════════════
log_section "Task IV — Storage"

ZRS=$(az deployment group show -g "$RG" --name "Task4-Storage" \
  --query "properties.outputs.zrsAccountName.value" -o tsv 2>/dev/null || echo "")
GRS=$(az deployment group show -g "$RG" --name "Task4-Storage" \
  --query "properties.outputs.grsAccountName.value" -o tsv 2>/dev/null || echo "")

if [[ -n "$ZRS" ]]; then
  check "ZRS account SKU = Standard_ZRS" \
    "az storage account show -g '$RG' -n '$ZRS' --query sku.name -o tsv" \
    "Standard_ZRS"
else
  echo -e "  ${YELLOW}⚠${NC}  Task IV not deployed yet (skipping storage checks)"
fi

if [[ -n "$GRS" ]]; then
  check "GRS account SKU = Standard_GRS" \
    "az storage account show -g '$RG' -n '$GRS' --query sku.name -o tsv" \
    "Standard_GRS"

  GRS_KEY=$(az storage account keys list -g "$RG" --account-name "$GRS" \
    --query "[0].value" -o tsv 2>/dev/null || echo "")
  check "File share ws11-share exists" \
    "az storage share show --account-name '$GRS' --account-key '$GRS_KEY' --name ws11-share --query name -o tsv" \
    "ws11-share"
fi

# ═══ Summary ══════════════════════════════════════════════════════════════════
echo ""
echo -e "${BOLD}══════════════════════════════════════${NC}"
TOTAL=$(( PASS + FAIL ))
echo -e "${BOLD}Results: ${GREEN}$PASS passed${NC} / ${RED}$FAIL failed${NC} / $TOTAL total${NC}"
echo -e "${BOLD}══════════════════════════════════════${NC}"

if [[ $FAIL -eq 0 ]]; then
  echo -e "${GREEN}${BOLD}All checks passed! Ready for submission.${NC}"
  exit 0
else
  echo -e "${RED}${BOLD}$FAIL check(s) failed. Review above and fix before submitting.${NC}"
  exit 1
fi
