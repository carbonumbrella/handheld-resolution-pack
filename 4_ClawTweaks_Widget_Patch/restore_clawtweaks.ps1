<#
.SYNOPSIS
    Restores the original unmodified XboxGamingBarHelper.exe from backup.
#>

[CmdletBinding()]
param(
    [string]$CustomHelperPath = ""
)

$ErrorActionPreference = "Stop"

# 0. Check / Request Administrator privileges
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host "Requesting Administrator privileges..." -ForegroundColor Yellow
    $argv = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    if ($CustomHelperPath) {
        $argv += @('-CustomHelperPath', "`"$CustomHelperPath`"")
    }
    Start-Process powershell.exe -Verb RunAs -ArgumentList $argv
    exit
}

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
    $tasks = Get-ScheduledTask | Where-Object { $_.TaskName -eq "ClawTweaksHelper" }
    foreach ($t in $tasks) {
        Stop-ScheduledTask -InputObject $t -ErrorAction SilentlyContinue
    }
    Start-Sleep -Milliseconds 800
} catch {}

$procs = Get-Process -Name "XboxGamingBarHelper" -ErrorAction SilentlyContinue
if ($procs) {
    $procs | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 800
}

Write-Host "[+] Restoring original file from $restoreSource..." -ForegroundColor Green
Copy-Item -Path $restoreSource -Destination $helperPath -Force
if ($stockMsixPath) {
    Copy-Item -Path $stockMsixPath -Destination $backupPath -Force
}

Write-Host "[*] Restarting ClawTweaks helper..." -ForegroundColor Yellow
try {
    $tasks = Get-ScheduledTask | Where-Object { $_.TaskName -eq "ClawTweaksHelper" }
    if ($tasks) {
        foreach ($t in $tasks) {
            Start-ScheduledTask -InputObject $t -ErrorAction SilentlyContinue
        }
    } else {
        Start-Process -FilePath $helperPath
    }
} catch {
    Start-Process -FilePath $helperPath
}

Get-Process -Name "GameBar", "XboxGamingBar" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

Write-Host "==========================================================" -ForegroundColor Cyan
Write-Host " RESTORE COMPLETED! Original helper is restored." -ForegroundColor Green
Write-Host "==========================================================" -ForegroundColor Cyan
