# =============================================================================
# rdgateway-setup.ps1
# Run this script INSIDE WS11 (via RDP) to configure Remote Desktop Gateway
# Right-click PowerShell → Run as Administrator
# =============================================================================

param(
    [string]$GRSAccountName = "",   # paste your GRS storage account name here
    [string]$GRSAccountKey  = "",   # paste access key from portal / deploy-task4.sh
    [string]$FileShareName  = "ws11-share",
    [string]$DriveLetter    = "S"
)

$ErrorActionPreference = "Stop"

function Write-Step { param($msg) Write-Host "`n[STEP] $msg" -ForegroundColor Cyan }
function Write-OK   { param($msg) Write-Host "[OK]   $msg" -ForegroundColor Green }
function Write-Warn { param($msg) Write-Host "[WARN] $msg" -ForegroundColor Yellow }

# ── Step 1: Install Windows Features ─────────────────────────────────────────
Write-Step "Installing RD Gateway Windows Features..."
$features = @(
    "RDS-Gateway",
    "RDS-Connection-Broker",
    "Web-Server",
    "Web-Mgmt-Console",
    "RSAT-RDS-Tools"
)
foreach ($feature in $features) {
    $installed = Get-WindowsFeature -Name $feature
    if (-not $installed.Installed) {
        Install-WindowsFeature -Name $feature -IncludeManagementTools | Out-Null
        Write-OK "Installed: $feature"
    } else {
        Write-OK "Already installed: $feature"
    }
}

# ── Step 2: Configure RD Gateway ─────────────────────────────────────────────
Write-Step "Configuring RD Gateway Manager..."
Import-Module RemoteDesktopServices -ErrorAction SilentlyContinue

# Create self-signed certificate for RD Gateway (or use existing)
$certStore = "Cert:\LocalMachine\My"
$existingCert = Get-ChildItem $certStore | Where-Object { $_.Subject -like "*WS11*" } | Select-Object -First 1

if (-not $existingCert) {
    Write-Step "Creating self-signed certificate..."
    $cert = New-SelfSignedCertificate `
        -DnsName $env:COMPUTERNAME `
        -CertStoreLocation $certStore `
        -NotAfter (Get-Date).AddYears(2)
    Write-OK "Certificate created: $($cert.Thumbprint)"
    $certThumb = $cert.Thumbprint
} else {
    Write-OK "Using existing cert: $($existingCert.Thumbprint)"
    $certThumb = $existingCert.Thumbprint
}

# Create RD Gateway Connection Authorization Policy (CAP)
Write-Step "Creating Connection Authorization Policy (CAP)..."
try {
    New-Item -Path "RDS:\GatewayServer\CAP" -Name "AzureProject-CAP" `
        -UserGroups "Administrators@BUILTIN" `
        -AuthMethod 1 `
        -ErrorAction Stop | Out-Null
    Write-OK "CAP created: AzureProject-CAP"
} catch {
    if ($_.Exception.Message -like "*already exists*") {
        Write-Warn "CAP already exists, skipping."
    } else { throw }
}

# Create RD Gateway Resource Authorization Policy (RAP)
Write-Step "Creating Resource Authorization Policy (RAP)..."
try {
    New-Item -Path "RDS:\GatewayServer\RAP" -Name "AzureProject-RAP" `
        -UserGroups "Administrators@BUILTIN" `
        -ComputerGroupType 2 `
        -ErrorAction Stop | Out-Null
    Write-OK "RAP created: AzureProject-RAP"
} catch {
    if ($_.Exception.Message -like "*already exists*") {
        Write-Warn "RAP already exists, skipping."
    } else { throw }
}

# Assign certificate to RD Gateway
Write-Step "Assigning certificate to RD Gateway..."
Set-Item -Path "RDS:\GatewayServer\SSLCertificate\Thumbprint" -Value $certThumb
Write-OK "Certificate assigned."

# Start & enable RD Gateway service
Write-Step "Starting RD Gateway service..."
Set-Service -Name TSGateway -StartupType Automatic
Start-Service -Name TSGateway -ErrorAction SilentlyContinue
$svc = Get-Service -Name TSGateway
Write-OK "RD Gateway service status: $($svc.Status)"

# ── Step 3: Map Azure File Share as S: Drive ──────────────────────────────────
Write-Step "Mapping Azure File Share ($FileShareName) as ${DriveLetter}: drive..."

if ([string]::IsNullOrEmpty($GRSAccountName) -or [string]::IsNullOrEmpty($GRSAccountKey)) {
    Write-Warn "GRSAccountName or GRSAccountKey not provided."
    Write-Warn "Manually run the net use command below after getting the key from Azure:"
    Write-Host ""
    Write-Host '  $key = "<YOUR_ACCESS_KEY>"' -ForegroundColor Yellow
    Write-Host '  net use S: \\<your-grs-account>.file.core.windows.net\ws11-share /user:Azure\<your-grs-account> $key /persistent:yes' -ForegroundColor Yellow
    Write-Host ""
} else {
    $uncPath = "\\$GRSAccountName.file.core.windows.net\$FileShareName"
    $username = "Azure\$GRSAccountName"

    # Remove existing mapping if present
    if (Get-PSDrive -Name $DriveLetter -ErrorAction SilentlyContinue) {
        Remove-PSDrive -Name $DriveLetter -Force
    }
    net use "${DriveLetter}:" /delete 2>$null | Out-Null

    # Map using net use for persistence across reboots
    $result = net use "${DriveLetter}:" $uncPath "/user:$username" $GRSAccountKey /persistent:yes 2>&1
    if ($LASTEXITCODE -eq 0) {
        Write-OK "${DriveLetter}: drive mapped to $uncPath"
    } else {
        Write-Warn "net use failed: $result"
        Write-Warn "Try mapping manually from File Explorer."
    }

    # Verify mount
    if (Test-Path "${DriveLetter}:\") {
        Write-OK "Drive ${DriveLetter}: is accessible. Files:"
        Get-ChildItem "${DriveLetter}:\" -ErrorAction SilentlyContinue | Select-Object -First 5 | Format-Table Name, Length
    }
}

# ── Step 4: Enable IIS (for Load Balancer health probe on w1 and w2) ──────────
Write-Step "Enabling IIS default site (for LB health probe)..."
try {
    Import-Module WebAdministration -ErrorAction SilentlyContinue
    Start-Website -Name "Default Web Site" -ErrorAction SilentlyContinue
    Write-OK "IIS Default Web Site started."
} catch {
    Write-Warn "IIS may not be installed on WS11. Run this on w1/w2 instead."
}

# ── Step 5: Firewall rules for RD Gateway ─────────────────────────────────────
Write-Step "Configuring Windows Firewall for RD Gateway (port 443)..."
netsh advfirewall firewall add rule name="RD Gateway HTTPS" protocol=TCP dir=in localport=443 action=allow 2>$null | Out-Null
Write-OK "Firewall rule added for port 443."

# ── Summary ───────────────────────────────────────────────────────────────────
Write-Host ""
Write-Host "═══════════════════════════════════════════════════" -ForegroundColor Green
Write-Host " RD Gateway Setup Complete on WS11" -ForegroundColor Green
Write-Host "═══════════════════════════════════════════════════" -ForegroundColor Green
Write-Host ""
Write-Host "  RD Gateway:  $env:COMPUTERNAME" -ForegroundColor White
Write-Host "  Certificate: $certThumb" -ForegroundColor White
Write-Host "  Port:        443 (HTTPS)" -ForegroundColor White
Write-Host "  S: Drive:    $(if ([string]::IsNullOrEmpty($GRSAccountName)) { 'Map manually' } else { $uncPath })" -ForegroundColor White
Write-Host ""
Write-Host "Connect from Mac via Microsoft Remote Desktop:" -ForegroundColor Cyan
Write-Host "  Host: <WS11 public IP>" -ForegroundColor Yellow
Write-Host "  Gateway: <WS11 public IP>:443" -ForegroundColor Yellow
Write-Host "  User: azureadmin" -ForegroundColor Yellow
Write-Host ""
