#!/usr/bin/env bash
# =============================================================================
# deploy-all.sh — MASTER BUILD SCRIPT
# Deploys all 4 tasks in the correct order with dependency checks.
#
# Usage:
#   ./scripts/deploy-all.sh              # deploy everything
#   ./scripts/deploy-all.sh --task 1     # deploy only task 1
#   ./scripts/deploy-all.sh --from 3     # deploy tasks 3 and 4 (resume)
#   ./scripts/deploy-all.sh --dry-run    # validate templates without deploying
# =============================================================================
set -euo pipefail
source "$(cd "$(dirname "$0")" && pwd)/config.sh"

TASK_ONLY=""
TASK_FROM=1
DRY_RUN=false

# ── Parse arguments ───────────────────────────────────────────────────────────
while [[ $# -gt 0 ]]; do
  case $1 in
    --task)  TASK_ONLY="$2"; shift 2 ;;
    --from)  TASK_FROM="$2"; shift 2 ;;
    --dry-run) DRY_RUN=true; shift ;;
    *) echo "Unknown option: $1"; exit 1 ;;
  esac
done

# ── Header ────────────────────────────────────────────────────────────────────
echo ""
echo -e "${BOLD}${BLUE}"
echo "╔══════════════════════════════════════════════════════════╗"
echo "║          Azure Final Project — Master Deploy             ║"
echo "║     Tasks: VNets | VMs | Security | Storage              ║"
echo "╚══════════════════════════════════════════════════════════╝"
echo -e "${NC}"

START_TIME=$(date +%s)
check_az

# ── Dry run: validate all templates ──────────────────────────────────────────
if $DRY_RUN; then
  log_section "Dry Run — Validating ARM Templates"
  for t in task1-vnets task2-vms task3-security task4-storage; do
    log_info "Validating $t.json..."
    az deployment group validate \
      --resource-group "$RG" \
      --template-file "$TEMPLATES_DIR/$t.json" \
      --output none 2>&1 | grep -E "error|Error|ERROR" || log_ok "$t.json is valid"
  done
  log_ok "All templates validated. Remove --dry-run to deploy."
  exit 0
fi

# ── Run selected tasks ────────────────────────────────────────────────────────
run_task() {
  local num="$1"
  local name="$2"
  local script="$3"

  if [[ -n "$TASK_ONLY" && "$TASK_ONLY" != "$num" ]]; then return; fi
  if [[ "$num" -lt "$TASK_FROM" ]]; then return; fi

  log_section "Deploying Task $num — $name"
  bash "$SCRIPT_DIR/$script"
  log_ok "Task $num done at $(date +%H:%M:%S)"
}

run_task 1 "VNets, Subnets & Peering"             "deploy-task1.sh"
run_task 2 "Availability Set, VMs & Load Balancer" "deploy-task2.sh"
run_task 3 "NSGs, Firewall, VPN & Routes"          "deploy-task3.sh"
run_task 4 "ZRS/GRS Storage & File Share"          "deploy-task4.sh"

# ── Summary ───────────────────────────────────────────────────────────────────
END_TIME=$(date +%s)
ELAPSED=$(( END_TIME - START_TIME ))
MINS=$(( ELAPSED / 60 ))
SECS=$(( ELAPSED % 60 ))

echo ""
echo -e "${BOLD}${GREEN}"
echo "╔══════════════════════════════════════════════════════════╗"
echo "║                ALL TASKS COMPLETE!                       ║"
echo "╚══════════════════════════════════════════════════════════╝"
echo -e "${NC}"
log_ok "Total time: ${MINS}m ${SECS}s"
log_info "Resource group: $RG"
log_info "Run ./scripts/verify-all.sh to confirm all resources are healthy"
log_info "Run ./scripts/package-submission.sh to create the submission ZIP"
