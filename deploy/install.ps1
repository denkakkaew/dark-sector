<#
.SYNOPSIS
    Installs, updates or rolls back Dark Sector on the exhibition kiosk (ticket 46).

.DESCRIPTION
    Run it from the unzipped release folder, the one holding DarkSector.exe:

        powershell -ExecutionPolicy Bypass -File .\install.ps1              # install or update
        powershell -ExecutionPolicy Bypass -File .\install.ps1 -Rollback    # back to the version before

    Install: copies the game, the kiosk launcher and the operator manual to
    C:\DarkSector (or -InstallDir) and puts a "Dark Sector" shortcut on the
    desktop. Starting on boot is setup-kiosk.ps1's job (KIOSK_SETUP.md).

    Update: the same command with a newer release. Before anything is replaced,
    the game's saved data (scores, settings, session log) is copied into
    <InstallDir>\data-backups\<date-time>\, and the running version is moved to
    <InstallDir>\previous\.

    Rollback: swaps <InstallDir>\previous\ back in. Running it again swaps
    forward. It does not touch the saved data; an older version reads the
    current data, and the copy made before the update is in data-backups.

    It never deletes the saved data in
    %APPDATA%\Godot\app_userdata\Dark Sector\ and never needs the internet.
#>
[CmdletBinding()]
param(
    [string]$InstallDir = "C:\DarkSector",
    [switch]$Rollback,
    [switch]$NoShortcut
)

$ErrorActionPreference = "Stop"
$Exe = "DarkSector.exe"
$Carried = @($Exe, "VERSION.txt", "INSTALL.md", "KIOSK_SETUP.md", "OPERATOR_MANUAL.pdf", "install.ps1",
    "DarkSectorKiosk.ps1", "setup-kiosk.ps1", "SHA256SUMS.txt")
$DataDir = Join-Path $env:APPDATA "Godot\app_userdata\Dark Sector"

function Get-Version([string]$Folder) {
    $file = Join-Path $Folder "VERSION.txt"
    if (Test-Path $file) { return (Get-Content $file -TotalCount 1).Trim() }
    return "unknown"
}

function Stop-IfRunning {
    if (Get-Process -Name "DarkSector" -ErrorAction SilentlyContinue) {
        throw "Dark Sector is running. Close it from the staff screen (system tab, the close-game button), so the kiosk launcher doesn't start it again, then run this again."
    }
}

function Backup-Data {
    if (-not (Test-Path $DataDir)) {
        Write-Host "No saved data yet ($DataDir); nothing to back up."
        return
    }
    $target = Join-Path $InstallDir ("data-backups\" + (Get-Date -Format "yyyyMMdd-HHmmss"))
    New-Item -ItemType Directory -Force $target | Out-Null
    # The data, not the engine's caches: the scores, their backups, settings and the session log.
    Get-ChildItem $DataDir -File | Where-Object { $_.Extension -in ".json", ".csv", ".cfg", ".bak" } |
        Copy-Item -Destination $target
    if (Test-Path (Join-Path $DataDir "backups")) {
        Copy-Item (Join-Path $DataDir "backups") -Destination $target -Recurse
    }
    Write-Host "Saved data copied to $target"
}

function Move-Files([string]$From, [string]$To) {
    New-Item -ItemType Directory -Force $To | Out-Null
    foreach ($name in $Carried) {
        $file = Join-Path $From $name
        if (Test-Path $file) { Move-Item $file (Join-Path $To $name) -Force }
    }
}

function Add-Shortcut {
    if ($NoShortcut) { return }
    $desktop = [Environment]::GetFolderPath("Desktop")
    $shell = New-Object -ComObject WScript.Shell
    $link = $shell.CreateShortcut((Join-Path $desktop "Dark Sector.lnk"))
    $link.TargetPath = Join-Path $InstallDir $Exe
    $link.WorkingDirectory = $InstallDir
    $link.Save()
    Write-Host "Desktop shortcut: Dark Sector"
}

Stop-IfRunning
$Previous = Join-Path $InstallDir "previous"

if ($Rollback) {
    if (-not (Test-Path (Join-Path $Previous $Exe))) {
        throw "There is no previous version in $Previous to roll back to."
    }
    $swap = Join-Path $InstallDir "swap"
    if (Test-Path $swap) { Remove-Item $swap -Recurse -Force }
    $from = Get-Version $InstallDir
    Move-Files $InstallDir $swap
    Move-Files $Previous $InstallDir
    Move-Files $swap $Previous
    Remove-Item $swap -Recurse -Force
    Write-Host "Rolled back: $from -> $(Get-Version $InstallDir). Run -Rollback again to return to $from."
    exit 0
}

$Source = $PSScriptRoot
if (-not (Test-Path (Join-Path $Source $Exe))) {
    throw "No $Exe next to this script. Run it from the unzipped release folder."
}
if ((Resolve-Path $Source).Path.TrimEnd("\") -eq ([IO.Path]::GetFullPath($InstallDir)).TrimEnd("\")) {
    throw "Run this from the unzipped release folder, not from $InstallDir."
}

# Check the files against the checksums made when the release was built.
$Sums = Join-Path $Source "SHA256SUMS.txt"
if (Test-Path $Sums) {
    foreach ($line in Get-Content $Sums) {
        if ($line -match "^([0-9a-fA-F]{64})\s+\*?(.+)$") {
            $actual = (Get-FileHash (Join-Path $Source $Matches[2]) -Algorithm SHA256).Hash
            if ($actual -ne $Matches[1].ToUpper()) { throw "$($Matches[2]) is damaged (checksum mismatch). Copy the release again." }
        }
    }
    Write-Host "Checksums OK."
}

$NewVersion = Get-Version $Source
New-Item -ItemType Directory -Force $InstallDir | Out-Null
if (Test-Path (Join-Path $InstallDir $Exe)) {
    $OldVersion = Get-Version $InstallDir
    Backup-Data
    if (Test-Path $Previous) { Remove-Item $Previous -Recurse -Force }
    Move-Files $InstallDir $Previous
    Write-Host "Kept $OldVersion in $Previous (for -Rollback)."
}
foreach ($name in $Carried) {
    $file = Join-Path $Source $name
    if (Test-Path $file) { Copy-Item $file (Join-Path $InstallDir $name) -Force }
}
Add-Shortcut
Write-Host "Installed Dark Sector $NewVersion in $InstallDir."
