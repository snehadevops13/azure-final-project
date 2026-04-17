# Azure Final Project

Complete infrastructure deployment for 4-task Azure project.

## Directory Structure

```
azure-final-project/
├── arm-templates/
│   ├── task1-vnets.json       VNets, Subnets, VNet Peering
│   ├── task2-vms.json         Availability Set, LB, w1, w2, WS11
│   ├── task3-security.json    NSGs, Firewall, VPN Gateways, Routes
│   └── task4-storage.json     ZRS + GRS Storage, File Share
├── scripts/
│   ├── config.sh              Edit this first — passwords, names, regions
│   ├── deploy-all.sh          Master build script (runs all 4 tasks)
│   ├── deploy-task1.sh        Task I only
│   ├── deploy-task2.sh        Task II only
│   ├── deploy-task3.sh        Task III only
│   ├── deploy-task4.sh        Task IV only
│   ├── verify-all.sh          Run all verification checks
│   ├── package-submission.sh  Build submission ZIP
│   └── cleanup.sh             Delete all Azure resources
├── rdgateway/
│   ├── rdgateway-setup.ps1    Run on WS11 (RDP) — RD Gateway + S: drive
│   └── install-iis-w1-w2.ps1 Run on w1 and w2 — IIS for LB health probe
├── docs/
│   └── access-details-template.txt
├── screenshots/               Drop your .png screenshots here
└── README.md
```

## Quick Start

### 1. Prerequisites (Mac)
```bash
# Install Azure CLI
brew install azure-cli

# Login
az login

# Verify
az account show
```

### 2. Configure
Edit `scripts/config.sh` — change `ADMIN_PASS` at minimum.

### 3. Deploy Everything
```bash
cd azure-final-project
chmod +x scripts/*.sh

# Full deploy (all 4 tasks)
./scripts/deploy-all.sh

# Or deploy one task at a time
./scripts/deploy-task1.sh
./scripts/deploy-task2.sh
./scripts/deploy-task3.sh   # takes 30-45 min
./scripts/deploy-task4.sh

# Resume from task 3 (if tasks 1+2 already done)
./scripts/deploy-all.sh --from 3
```

### 4. Verify
```bash
./scripts/verify-all.sh
```
All checks should show ✓.

### 5. After VMs Deploy — Run on w1 and w2 (via RDP)
```
rdgateway/install-iis-w1-w2.ps1
```

### 6. RD Gateway on WS11 (via RDP from Mac)
```
rdgateway/rdgateway-setup.ps1 -GRSAccountName "yourname" -GRSAccountKey "yourkey"
```

### 7. Screenshots
Take all 14+ screenshots. Save them to `screenshots/` folder using these names:
- task1-vnet-list.png
- task1-vnet-peering.png
- task1-subnets.png
- task2-availability-set.png
- task2-vms-running.png
- task2-lb-backend.png
- task2-lb-rules.png
- task3-nsg-rules.png
- task3-firewall-status.png
- task3-vpn-connected.png
- task3-route-table.png
- task4-storage-zrs.png
- task4-storage-grs.png
- task4-fileshare-mounted.png

### 8. Package Submission
```bash
./scripts/package-submission.sh
```
Creates `~/Desktop/AzureProject_Submission.zip` with templates + access-details + screenshots.

## Deployment Times
| Task | Resources | Time |
|------|-----------|------|
| I    | VNets, Peering | ~3 min |
| II   | VMs, LB, AvailSet | ~12 min |
| III  | NSGs, Firewall, VPN GW | ~35 min |
| IV   | Storage Accounts | ~2 min |
| **Total** | | **~52 min** |

## Cost Estimate (per hour while running)
- 3× Standard_B2ms VMs: ~$0.35/hr
- Azure Firewall: ~$1.25/hr
- 2× VPN Gateways (VpnGw1): ~$0.70/hr
- Storage: negligible

**Run `./scripts/cleanup.sh` after submission to avoid ongoing charges.**
