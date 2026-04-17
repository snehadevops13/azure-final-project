#!/usr/bin/env bash
# =============================================================================
# verify-vms.sh — Verify Step 5 (IIS on w1/w2) and Step 6 (RD Gateway on WS11)
# Uses Azure Run Command — no RDP required
# Exit code 0 = all checks pass, 1 = one or more checks failed
# =============================================================================
set -uo pipefail
source "$(cd "$(dirname "$0")" && pwd)/config.sh"
check_az

PASS=0; FAIL=0

check() {
  local label="$1" result="$2" expected="$3"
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

run_on_vm() {
  local vm="$1" script="$2"
  az vm run-command invoke \
    -g "$RG" -n "$vm" \
    --command-id RunPowerShellScript \
    --scripts "$script" \
    -o json 2>/dev/null \
  | python3 -c "
import json,sys
d=json.load(sys.stdin)
for v in d.get('value',[]):
    if v.get('message','').strip():
        print(v['message'])
" 2>/dev/null || echo "__FAILED__"
}

# ═══ STEP 5 — IIS on w1 ══════════════════════════════════════════════════════
log_section "Step 5 — IIS on w1"

log_info "Querying w1 via Run Command (this takes ~20s)..."
W1=$(run_on_vm "w1" '
$iis   = Get-Service W3SVC -ErrorAction SilentlyContinue
$probe = (Invoke-WebRequest -Uri http://localhost -UseBasicParsing -TimeoutSec 5 -ErrorAction SilentlyContinue).StatusCode
$page  = (Invoke-WebRequest -Uri http://localhost -UseBasicParsing -TimeoutSec 5 -ErrorAction SilentlyContinue).Content
$fw    = (Get-NetFirewallPortFilter | Where-Object { $_.LocalPort -eq 80 } | Measure-Object).Count
Write-Host "IIS_STATUS=$($iis.Status)"
Write-Host "IIS_STARTTYPE=$($iis.StartType)"
Write-Host "HTTP_PROBE=$probe"
Write-Host "PAGE_CONTENT=$page"
Write-Host "FW_RULES_80=$fw"
')

check "w1 — IIS service Running"              "$W1" "IIS_STATUS=Running"
check "w1 — IIS StartType Automatic"          "$W1" "IIS_STARTTYPE=Automatic"
check "w1 — HTTP health probe returns 200"    "$W1" "HTTP_PROBE=200"
check "w1 — Default page shows hostname"      "$W1" "Hello from w1"
check "w1 — Firewall allows port 80"          "$W1" "FW_RULES_80=[1-9]"

# ═══ STEP 5 — IIS on w2 ══════════════════════════════════════════════════════
log_section "Step 5 — IIS on w2"

log_info "Querying w2 via Run Command (this takes ~20s)..."
W2=$(run_on_vm "w2" '
$iis   = Get-Service W3SVC -ErrorAction SilentlyContinue
$probe = (Invoke-WebRequest -Uri http://localhost -UseBasicParsing -TimeoutSec 5 -ErrorAction SilentlyContinue).StatusCode
$page  = (Invoke-WebRequest -Uri http://localhost -UseBasicParsing -TimeoutSec 5 -ErrorAction SilentlyContinue).Content
$fw    = (Get-NetFirewallPortFilter | Where-Object { $_.LocalPort -eq 80 } | Measure-Object).Count
Write-Host "IIS_STATUS=$($iis.Status)"
Write-Host "IIS_STARTTYPE=$($iis.StartType)"
Write-Host "HTTP_PROBE=$probe"
Write-Host "PAGE_CONTENT=$page"
Write-Host "FW_RULES_80=$fw"
')

check "w2 — IIS service Running"              "$W2" "IIS_STATUS=Running"
check "w2 — IIS StartType Automatic"          "$W2" "IIS_STARTTYPE=Automatic"
check "w2 — HTTP health probe returns 200"    "$W2" "HTTP_PROBE=200"
check "w2 — Default page shows hostname"      "$W2" "Hello from w2"
check "w2 — Firewall allows port 80"          "$W2" "FW_RULES_80=[1-9]"

# ═══ Load Balancer — end-to-end test ═════════════════════════════════════════
log_section "Step 5 — Load Balancer End-to-End"

LB_IP=$(az network public-ip show -g "$RG" -n "$LB_PIP" --query ipAddress -o tsv 2>/dev/null || echo "")

if [[ -n "$LB_IP" ]]; then
  log_info "Testing Load Balancer at http://$LB_IP ..."
  LB_HITS_W1=0; LB_HITS_W2=0
  for i in {1..6}; do
    RESP=$(curl -s --max-time 5 "http://$LB_IP" 2>/dev/null || echo "")
    echo "$RESP" | grep -qi "Hello from w1" && (( LB_HITS_W1++ )) || true
    echo "$RESP" | grep -qi "Hello from w2" && (( LB_HITS_W2++ )) || true
  done
  check "LB routes traffic to w1"   "$LB_HITS_W1" "[1-9]"
  check "LB routes traffic to w2"   "$LB_HITS_W2" "[1-9]"
  check "LB public IP is set"       "$LB_IP"       "\."
  echo -e "    ${CYAN}LB IP:${NC} $LB_IP  |  w1 hits: $LB_HITS_W1  |  w2 hits: $LB_HITS_W2 (out of 6 requests)"
else
  echo -e "  ${YELLOW}⚠${NC}  Could not get LB public IP — skipping end-to-end test"
fi

# ═══ STEP 6 — RD Gateway on WS11 ═════════════════════════════════════════════
log_section "Step 6 — RD Gateway on WS11"

log_info "Querying WS11 via Run Command (this takes ~30s)..."
WS11=$(run_on_vm "WS11" '
Import-Module RemoteDesktopServices -ErrorAction SilentlyContinue

# 1. RD Gateway service
$gw = Get-Service TSGateway -ErrorAction SilentlyContinue
Write-Host "GW_STATUS=$($gw.Status)"
Write-Host "GW_STARTTYPE=$($gw.StartType)"

# 2. SSL certificate
$cert = Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.Subject -like "*WS11*" } | Select-Object -First 1
if ($cert) {
    Write-Host "CERT_THUMBPRINT=$($cert.Thumbprint)"
    Write-Host "CERT_SUBJECT=$($cert.Subject)"
    Write-Host "CERT_EXPIRY=$($cert.NotAfter)"
} else {
    Write-Host "CERT_THUMBPRINT=NONE"
}

# 3. CAP / RAP via WMI
$caps = Get-WmiObject -Namespace "root\CIMV2\TerminalServices" -Class "Win32_TSGatewayConnectionAuthorizationPolicy" -ErrorAction SilentlyContinue
$raps = Get-WmiObject -Namespace "root\CIMV2\TerminalServices" -Class "Win32_TSGatewayResourceAuthorizationPolicy" -ErrorAction SilentlyContinue
Write-Host "CAP_COUNT=$($caps.Count)"
Write-Host "RAP_COUNT=$($raps.Count)"
$caps | ForEach-Object { Write-Host "CAP_NAME=$($_.Name)" }
$raps | ForEach-Object { Write-Host "RAP_NAME=$($_.Name)" }

# 4. S: drive
if (Test-Path "S:\") {
    $drv = Get-PSDrive S -ErrorAction SilentlyContinue
    $freeGB = [math]::Round($drv.Free / 1GB, 2)
    $netUse = (net use S: 2>$null) -join " "
    $uncPath = (net use | Select-String "S:") -replace "\s+"," "
    Write-Host "SDRIVE_MOUNTED=true"
    Write-Host "SDRIVE_ROOT=$($drv.Root)"
    Write-Host "SDRIVE_FREE_GB=$freeGB"
    Write-Host "SDRIVE_UNC=$uncPath"
} else {
    Write-Host "SDRIVE_MOUNTED=false"
    Write-Host "SDRIVE_UNC=none"
}

# 5. IIS on WS11
$iis = Get-Service W3SVC -ErrorAction SilentlyContinue
Write-Host "IIS_STATUS=$($iis.Status)"

# 6. Firewall port 443
$fw443 = (Get-NetFirewallPortFilter | Where-Object { $_.LocalPort -eq 443 } | Measure-Object).Count
Write-Host "FW_RULES_443=$fw443"

# 7. Azure Files SMB connectivity
$smb = Test-NetConnection -ComputerName "azprojgrsvcujberzs4c5a.file.core.windows.net" -Port 445 -WarningAction SilentlyContinue -ErrorAction SilentlyContinue
Write-Host "SMB_445=$($smb.TcpTestSucceeded)"
')

check "WS11 — RD Gateway service Running"          "$WS11" "GW_STATUS=Running"
check "WS11 — RD Gateway StartType Automatic"      "$WS11" "GW_STARTTYPE=Automatic"
check "WS11 — SSL certificate present (CN=WS11)"   "$WS11" "CERT_SUBJECT=CN=WS11"
check "WS11 — CAP policy exists"                   "$WS11" "CAP_NAME=AzureProject-CAP"
check "WS11 — RAP policy exists"                   "$WS11" "RAP_NAME=AzureProject-RAP"
check "WS11 — S: drive mounted"                    "$WS11" "SDRIVE_MOUNTED=true"
check "WS11 — S: drive root is Azure File Share"   "$WS11" "SDRIVE_UNC=.*file.core.windows.net"
check "WS11 — IIS service Running"                 "$WS11" "IIS_STATUS=Running"
check "WS11 — Firewall allows port 443"            "$WS11" "FW_RULES_443=[1-9]"
check "WS11 — Azure Files SMB port 445 reachable"  "$WS11" "SMB_445=True"

# Print S: drive details
SDRIVE_ROOT=$(echo "$WS11" | grep "SDRIVE_ROOT=" | cut -d= -f2)
SDRIVE_FREE=$(echo "$WS11" | grep "SDRIVE_FREE_GB=" | cut -d= -f2)
CERT_EXPIRY=$(echo "$WS11" | grep "CERT_EXPIRY=" | cut -d= -f2)
[[ -n "$SDRIVE_ROOT" ]]  && echo -e "    ${CYAN}S: Root:${NC}  $SDRIVE_ROOT"
[[ -n "$SDRIVE_FREE" ]]  && echo -e "    ${CYAN}S: Free:${NC}  ${SDRIVE_FREE} GB"
[[ -n "$CERT_EXPIRY" ]]  && echo -e "    ${CYAN}Cert Exp:${NC} $CERT_EXPIRY"

# ═══ Summary ══════════════════════════════════════════════════════════════════
echo ""
echo -e "${BOLD}══════════════════════════════════════${NC}"
TOTAL=$(( PASS + FAIL ))
echo -e "${BOLD}Results: ${GREEN}$PASS passed${NC} / ${RED}$FAIL failed${NC} / $TOTAL total${NC}"
echo -e "${BOLD}══════════════════════════════════════${NC}"

if [[ $FAIL -eq 0 ]]; then
  echo -e "${GREEN}${BOLD}All VM checks passed!${NC}"
  exit 0
else
  echo -e "${RED}${BOLD}$FAIL check(s) failed. Review above.${NC}"
  exit 1
fi
