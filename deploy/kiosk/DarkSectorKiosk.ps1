<#
.SYNOPSIS
    Keeps Dark Sector running on the kiosk (tickets 55, 58).

.DESCRIPTION
    Started at logon of the kiosk account (setup-kiosk.ps1 registers it, or
    Shell Launcher runs it as the account's shell). It:

      1. waits until Windows has a desktop and a screen (or -DisplayTimeout
         passes), plus -StartDelay seconds for drivers and the touch panel;
      2. starts DarkSector.exe and waits for it to exit;
      3. if staff closed the game with the close-game button on the staff
         screen (the game leaves staff_exit.flag in its data folder), stops;
      4. otherwise (a crash, Alt+F4, Task Manager) starts it again after
         -RestartDelay seconds. More than -BurstLimit restarts within
         -BurstSeconds is a crash loop: it waits -BackoffSeconds first.

    Every start and exit goes in launcher.log in the game's data folder,
    %APPDATA%\Godot\app_userdata\Dark Sector\, kept to its last 1,000 lines.
    It never needs the internet.

        powershell -NoProfile -ExecutionPolicy Bypass -File C:\DarkSector\DarkSectorKiosk.ps1
#>
[CmdletBinding()]
param(
    # The game; by default the DarkSector.exe next to this script.
    [string]$Exe = (Join-Path $PSScriptRoot "DarkSector.exe"),
    # The game's data folder, where the staff flag and the log live.
    [string]$DataDir = (Join-Path $env:APPDATA "Godot\app_userdata\Dark Sector"),
    [int]$StartDelay = 10,
    [int]$DisplayTimeout = 120,
    [int]$RestartDelay = 3,
    [int]$BurstLimit = 5,
    [int]$BurstSeconds = 120,
    [int]$BackoffSeconds = 60,
    # For testing on a development PC: stop after this many starts (0 = never).
    [int]$MaxStarts = 0,
    # Extra arguments for the game (testing).
    [string]$GameArgs = ""
)

$ErrorActionPreference = "Stop"
$Flag = Join-Path $DataDir "staff_exit.flag"
$Log = Join-Path $DataDir "launcher.log"
$MaxLogLines = 1000

function Write-Log([string]$Message) {
    $line = "{0}  {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Message
    try {
        New-Item -ItemType Directory -Force $DataDir | Out-Null
        Add-Content -Path $Log -Value $line -Encoding UTF8
        $lines = @(Get-Content $Log -Encoding UTF8)
        if ($lines.Count -gt $MaxLogLines) {
            Set-Content -Path $Log -Value $lines[-$MaxLogLines..-1] -Encoding UTF8
        }
    } catch {
        # A log that can't be written must never stop the kiosk.
    }
    Write-Verbose $line
}

# Windows has a desktop when the window manager runs and the primary screen
# reports a size. Under Shell Launcher there is no Explorer, so that isn't asked.
function Test-DisplayReady {
    if (-not (Get-Process -Name "dwm" -ErrorAction SilentlyContinue)) { return $false }
    try {
        Add-Type -AssemblyName System.Windows.Forms
        $screen = [System.Windows.Forms.Screen]::PrimaryScreen
        return ($null -ne $screen) -and ($screen.Bounds.Width -gt 0) -and ($screen.Bounds.Height -gt 0)
    } catch {
        return $false
    }
}

function Wait-Display {
    $deadline = (Get-Date).AddSeconds($DisplayTimeout)
    while (-not (Test-DisplayReady)) {
        if ((Get-Date) -gt $deadline) {
            Write-Log "No screen after $DisplayTimeout s; starting the game anyway."
            return
        }
        Start-Sleep -Seconds 2
    }
    if ($StartDelay -gt 0) { Start-Sleep -Seconds $StartDelay }
}

if (-not (Test-Path $Exe)) {
    Write-Log "Not found: $Exe. Nothing to start."
    exit 1
}
# A flag left from before (staff closed the game, then the PC was restarted)
# must not stop this start.
if (Test-Path $Flag) { Remove-Item $Flag -Force -ErrorAction SilentlyContinue }

Write-Log "Launcher started ($Exe)."
Wait-Display

$starts = 0
$recent = New-Object System.Collections.Generic.List[datetime]
while ($true) {
    $starts += 1
    $began = Get-Date
    Write-Log "Starting the game (start $starts)."
    try {
        $startArgs = @{ FilePath = $Exe; WorkingDirectory = (Split-Path $Exe -Parent); PassThru = $true }
        if ($GameArgs) { $startArgs["ArgumentList"] = $GameArgs }
        $process = Start-Process @startArgs
        $process.WaitForExit()
        $code = $process.ExitCode
    } catch {
        $code = "could not start: $($_.Exception.Message)"
    }
    $ran = [int]((Get-Date) - $began).TotalSeconds

    if (Test-Path $Flag) {
        Remove-Item $Flag -Force -ErrorAction SilentlyContinue
        Write-Log "Staff closed the game after $ran s. Launcher stopped."
        exit 0
    }
    Write-Log "The game exited (code $code) after $ran s without the staff button; starting it again."

    if ($MaxStarts -gt 0 -and $starts -ge $MaxStarts) {
        Write-Log "Stopping after $starts starts (-MaxStarts)."
        exit 0
    }

    # Crash-loop guard: count the restarts inside the last BurstSeconds.
    $now = Get-Date
    $recent.Add($now)
    $recent.RemoveAll([Predicate[datetime]]{ param($t) ($now - $t).TotalSeconds -gt $BurstSeconds }) | Out-Null
    if ($recent.Count -gt $BurstLimit) {
        Write-Log "$($recent.Count) restarts in $BurstSeconds s: waiting $BackoffSeconds s before the next."
        Start-Sleep -Seconds $BackoffSeconds
        $recent.Clear()
    } else {
        Start-Sleep -Seconds $RestartDelay
    }
}
