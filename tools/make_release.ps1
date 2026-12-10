<#
.SYNOPSIS
    Builds the kiosk release package (ticket 46): build\release\DarkSector-<version>.zip

.DESCRIPTION
    Exports the "Windows Desktop" preset (the game data is embedded in the
    .exe), then zips it with the install script, the install guide, the kiosk
    checklist, the kiosk launcher and its setup script, the operator manual
    (PDF; build it first with tools/build_manual.py), a VERSION.txt and SHA-256
    checksums. The version is
    application/config/version in project.godot: bump it there for every
    build handed to the client.

        powershell -ExecutionPolicy Bypass -File tools\make_release.ps1 -Godot "C:\path\to\Godot_v4.6.3-stable_win64_console.exe"

    -Godot can also come from the GODOT environment variable. Needs the
    Godot 4.6.3 export templates installed.
#>
[CmdletBinding()]
param([string]$Godot = $env:GODOT)

$ErrorActionPreference = "Stop"
$Root = Split-Path $PSScriptRoot -Parent
if (-not $Godot -or -not (Test-Path $Godot)) {
    throw "Give the Godot 4.6.3 console executable with -Godot <path> (or set GODOT)."
}

$ProjectFile = Join-Path $Root "project.godot"
$match = Select-String -Path $ProjectFile -Pattern '^config/version="([^"]+)"'
if (-not $match) { throw "project.godot has no application/config/version." }
$Version = $match.Matches[0].Groups[1].Value

$Name = "DarkSector-$Version"
$Out = Join-Path $Root "build\release\$Name"
$Zip = Join-Path $Root "build\release\$Name.zip"
if (Test-Path $Out) { Remove-Item $Out -Recurse -Force }
if (Test-Path $Zip) { Remove-Item $Zip -Force }
New-Item -ItemType Directory -Force $Out | Out-Null

# A headless Godot run can rewrite project.godot (comments, plugin entries);
# put it back exactly as it was afterwards.
$Saved = [IO.File]::ReadAllBytes($ProjectFile)
try {
    & $Godot --headless --path $Root --export-release "Windows Desktop" (Join-Path $Out "DarkSector.exe") | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Godot export failed (exit $LASTEXITCODE)." }
} finally {
    [IO.File]::WriteAllBytes($ProjectFile, $Saved)
}
if (-not (Test-Path (Join-Path $Out "DarkSector.exe"))) { throw "The export made no DarkSector.exe." }

Copy-Item (Join-Path $Root "deploy\install.ps1") $Out
Copy-Item (Join-Path $Root "deploy\INSTALL.md") $Out
Copy-Item (Join-Path $Root "KIOSK_SETUP.md") $Out
Copy-Item (Join-Path $Root "deploy\kiosk\DarkSectorKiosk.ps1") $Out
Copy-Item (Join-Path $Root "deploy\kiosk\setup-kiosk.ps1") $Out
$Manual = Join-Path $Root "deploy\OPERATOR_MANUAL.pdf"
if (-not (Test-Path $Manual)) { throw "No deploy\OPERATOR_MANUAL.pdf: run python tools\build_manual.py first." }
Copy-Item $Manual $Out
Set-Content -Path (Join-Path $Out "VERSION.txt") -Value $Version -Encoding ASCII

$Lines = foreach ($file in Get-ChildItem $Out -File | Sort-Object Name) {
    "{0}  {1}" -f (Get-FileHash $file.FullName -Algorithm SHA256).Hash.ToLower(), $file.Name
}
Set-Content -Path (Join-Path $Out "SHA256SUMS.txt") -Value $Lines -Encoding ASCII

Compress-Archive -Path (Join-Path $Out "*") -DestinationPath $Zip
$ZipHash = (Get-FileHash $Zip -Algorithm SHA256).Hash.ToLower()
Write-Host "Release $Version"
Write-Host "  $Zip"
Write-Host "  SHA-256 $ZipHash"
