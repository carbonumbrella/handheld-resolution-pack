<#
.SYNOPSIS
    Restores the original unmodified XboxGamingBarHelper.exe from backup.
#>

[CmdletBinding()]
param(
    [string]$CustomHelperPath = ""
)

$ErrorActionPreference = "Stop"

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host " ClawTweaks Helper Restore to Original" -ForegroundColor Cyan
Write-Host "==========================================================" -ForegroundColor Cyan

$helperPath = $CustomHelperPath
if ([string]::IsNullOrWhiteSpace($helperPath)) {
    $packages = Get-ChildItem -Path "$env:LOCALAPPDATA\Packages" -Filter "*ClawTweaks*" -Directory -ErrorAction SilentlyContinue
    foreach ($pkg in $packages) {
        $candidate = Join-Path $pkg.FullName "LocalCache\ClawTweaks\Helper\XboxGamingBarHelper.exe"
        if (Test-Path $candidate) {
            $helperPath = $candidate
            break
        }
    }
}

if (-not $helperPath -or -not (Test-Path $helperPath)) {
    Write-Error "Could not find XboxGamingBarHelper.exe."
    exit 1
}

# Locate pristine stock binary from current MSIX package
$stockMsixPath = $null
$msixPkg = Get-AppxPackage -Name "MSIClaw.ClawTweaks" -ErrorAction SilentlyContinue
if ($msixPkg -and $msixPkg.InstallLocation) {
    $msixCandidate = Join-Path $msixPkg.InstallLocation "XboxGamingBarHelper\XboxGamingBarHelper.exe"
    if (Test-Path $msixCandidate) {
        $stockMsixPath = $msixCandidate
        Write-Host "[+] Found pristine MSIX package source: $stockMsixPath" -ForegroundColor Green
    }
}

$backupPath = "$helperPath.original.bak"
$restoreSource = if ($stockMsixPath) { $stockMsixPath } else { $backupPath }

if (-not (Test-Path $restoreSource)) {
    Write-Error "Neither MSIX stock binary nor backup file ($backupPath) exists. Nothing to restore."
    exit 1
}

Write-Host "[*] Stopping running helper processes..." -ForegroundColor Yellow
try {
    schtasks /End /TN "\ClawTweaks\ClawTweaksHelper" 2>$null | Out-Null
} catch {}
try {
    $tasks = Get-ScheduledTask | Where-Object { $_.TaskName -eq "ClawTweaksHelper" }
    foreach ($t in $tasks) {
        Stop-ScheduledTask -InputObject $t -ErrorAction SilentlyContinue
    }
} catch {}

$stopWait = 10
while ($stopWait -gt 0) {
    $procs = Get-Process -Name "XboxGamingBarHelper" -ErrorAction SilentlyContinue
    if (-not $procs) { break }
    $procs | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 400
    $stopWait--
}

Write-Host "[+] Restoring original file from $restoreSource..." -ForegroundColor Green
Copy-Item -Path $restoreSource -Destination $helperPath -Force
if ($stockMsixPath) {
    Copy-Item -Path $stockMsixPath -Destination $backupPath -Force
}

Write-Host "[*] Restarting ClawTweaks helper..." -ForegroundColor Yellow
$started = $false
try {
    schtasks /Run /TN "\ClawTweaks\ClawTweaksHelper" 2>$null | Out-Null
    $started = $true
} catch {}

if (-not $started) {
    try {
        $tasks = Get-ScheduledTask | Where-Object { $_.TaskName -eq "ClawTweaksHelper" }
        if ($tasks) {
            foreach ($t in $tasks) {
                Start-ScheduledTask -InputObject $t -ErrorAction SilentlyContinue
            }
            $started = $true
        }
    } catch {}
}

if (-not $started) {
    Start-Process -FilePath $helperPath
}
Start-Sleep -Milliseconds 800

Get-Process -Name "GameBar", "XboxGamingBar", "GameBarFTServer" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host " RESTORE COMPLETED! Original helper is restored." -ForegroundColor Green
Write-Host "==========================================================" -ForegroundColor Cyan
