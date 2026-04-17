#!/usr/bin/env bash
# =============================================================================
# config.sh — Shared configuration for all deploy scripts
# Edit ONLY this file to change resource names / passwords / regions
# =============================================================================

# ── Azure Subscription & Resource Group ──────────────────────────────────────
export RG="AzureFinalProject-RG"
export LOCATION="eastus"
export LOCATION2="eastus2"

# ── VM Admin Credentials ─────────────────────────────────────────────────────
# IMPORTANT: change this password before deploying
export ADMIN_USER="azureadmin"
export ADMIN_PASS="AzureP@ssw0rd2026!"   # min 12 chars, upper+lower+digit+special

# ── VNet Names ────────────────────────────────────────────────────────────────
export VNET1="EastUS-VNet"
export VNET2="EastUS2-VNet"

# ── VM Names ─────────────────────────────────────────────────────────────────
export VM_W1="w1"
export VM_W2="w2"
export VM_WS11="WS11"

# ── Load Balancer ─────────────────────────────────────────────────────────────
export LB_NAME="WebServers-LB"
export LB_PIP="LB-Frontend-IP"

# ── Security ──────────────────────────────────────────────────────────────────
export NSG1="EastUS-NSG"
export NSG2="EastUS2-NSG"
export FW_NAME="EastUS2-Firewall"
export VPN_GW1="EastUS-GW"
export VPN_GW2="EastUS2-GW"

# ── Storage (set unique names — storage account names must be globally unique) ─
# Leave blank to auto-generate from resource group ID
export ZRS_ACCOUNT=""   # e.g. "myprojectzrs2024"  (leave blank to auto-generate)
export GRS_ACCOUNT=""   # e.g. "myprojectgrs2024"  (leave blank to auto-generate)
export FILE_SHARE="ws11-share"
export BLOB_CONTAINER="projectdata"

# ── ARM Template paths (relative to project root) ────────────────────────────
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
export TEMPLATES_DIR="$PROJECT_ROOT/arm-templates"

# ── Colours ───────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

log_info()    { echo -e "${CYAN}[INFO]${NC}  $*"; }
log_ok()      { echo -e "${GREEN}[OK]${NC}    $*"; }
log_warn()    { echo -e "${YELLOW}[WARN]${NC}  $*"; }
log_error()   { echo -e "${RED}[ERROR]${NC} $*"; }
log_section() { echo -e "\n${BOLD}${BLUE}══════════════════════════════════════${NC}"; \
                echo -e "${BOLD}${BLUE}  $*${NC}"; \
                echo -e "${BOLD}${BLUE}══════════════════════════════════════${NC}"; }

check_az() {
  if ! command -v az &>/dev/null; then
    log_error "Azure CLI not found. Install with: brew install azure-cli"
    exit 1
  fi
  if ! az account show &>/dev/null; then
    log_error "Not logged in. Run: az login"
    exit 1
  fi
  log_ok "Azure CLI ready. Subscription: $(az account show --query name -o tsv)"
}
