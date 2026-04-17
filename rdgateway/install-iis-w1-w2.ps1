# =============================================================================
# install-iis-w1-w2.ps1
# Run this on w1 AND w2 (via RDP) to install IIS so the LB health probe works
# Right-click PowerShell → Run as Administrator
# =============================================================================

Write-Host "[STEP] Installing IIS Web Server..." -ForegroundColor Cyan
Install-WindowsFeature -Name Web-Server -IncludeManagementTools

Write-Host "[STEP] Creating default IIS page..." -ForegroundColor Cyan
$html = @"
<!DOCTYPE html>
<html>
<head><title>$env:COMPUTERNAME - Azure LB Test</title></head>
<body style="font-family:Arial;padding:40px;background:#f0f4f8">
  <h1 style="color:#1a6fc4">Hello from $env:COMPUTERNAME</h1>
  <p>Load Balancer is routing traffic to this VM.</p>
  <p><strong>VM Name:</strong> $env:COMPUTERNAME</p>
  <p><strong>Hostname:</strong> $env:COMPUTERNAME.$env:USERDNSDOMAIN</p>
  <p><strong>Time:</strong> $(Get-Date)</p>
</body>
</html>
"@
$html | Set-Content -Path "C:\inetpub\wwwroot\index.html" -Encoding UTF8

Write-Host "[STEP] Starting W3SVC (IIS)..." -ForegroundColor Cyan
Set-Service -Name W3SVC -StartupType Automatic
Start-Service -Name W3SVC

Write-Host "[STEP] Allowing HTTP through Windows Firewall..." -ForegroundColor Cyan
netsh advfirewall firewall add rule name="Allow HTTP" protocol=TCP dir=in localport=80 action=allow 2>$null | Out-Null

Write-Host ""
Write-Host "IIS installed on $env:COMPUTERNAME" -ForegroundColor Green
Write-Host "Test: http://localhost  should show the VM name page" -ForegroundColor Yellow
Write-Host "LB health probe on port 80 will now return 200 OK" -ForegroundColor Green
