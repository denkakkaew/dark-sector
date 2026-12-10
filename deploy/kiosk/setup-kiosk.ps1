<#
.SYNOPSIS
    Sets the kiosk PC up to start Dark Sector on its own (tickets 55, 58).

.DESCRIPTION
    Run once, as an administrator, after install.ps1 has put the game in
    C:\DarkSector (or -InstallDir):

        powershell -ExecutionPolicy Bypass -File C:\DarkSector\setup-kiosk.ps1 -KioskUser kiosk
        powershell -ExecutionPolicy Bypass -File C:\DarkSector\setup-kiosk.ps1 -KioskUser kiosk -WhatIf
        powershell -ExecutionPolicy Bypass -File C:\DarkSector\setup-kiosk.ps1 -KioskUser kiosk -Remove

    It does three things, on any Windows edition:
      - registers a scheduled task, "Dark Sector Kiosk", that runs the
        launcher (DarkSectorKiosk.ps1) hidden whenever -KioskUser signs in.
        The launcher waits for the screen, starts the game and starts it again
        if it closes or freezes for -HangSeconds (30), unless staff closed it
        from the staff screen;
      - sets sleep, hibernate and screen-off to never while on mains power, and
        the power button to shut down;
      - turns Windows' edge swipes off for every account (machine policy).

    What it leaves to you (KIOSK_SETUP.md has every step): creating the kiosk
    account, signing it in automatically, the per-account lockdown policies and,
    on Enterprise/Education/IoT, Shell Launcher. -WhatIf shows what would change
    and changes nothing. -Remove deletes the task and the edge-swipe policy;
    power settings are left as they are (it prints how to change them back).
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Parameter(Mandatory = $true)][string]$KioskUser,
    [string]$InstallDir = "C:\DarkSector",
    # How long the game may go without a heartbeat before the launcher restarts
    # it (ticket 61). 0 turns the freeze watchdog off. Run setup again to change.
    [ValidateRange(0, 3600)][int]$HangSeconds = 30,
    [switch]$Remove
)

$ErrorActionPreference = "Stop"
$TaskName = "Dark Sector Kiosk"
$Launcher = Join-Path $InstallDir "DarkSectorKiosk.ps1"
$EdgeKey = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\EdgeUI"

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin -and -not $WhatIfPreference) {
    throw "Run this as an administrator (right-click PowerShell > Run as administrator)."
}

if ($Remove) {
    if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
        if ($PSCmdlet.ShouldProcess($TaskName, "Unregister scheduled task")) {
            Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
            Write-Host "Removed the scheduled task '$TaskName'."
        }
    } else {
        Write-Host "No scheduled task '$TaskName' to remove."
    }
    if ((Test-Path $EdgeKey) -and $null -ne (Get-ItemProperty $EdgeKey -Name AllowEdgeSwipe -ErrorAction SilentlyContinue)) {
        if ($PSCmdlet.ShouldProcess("$EdgeKey\AllowEdgeSwipe", "Remove policy")) {
            Remove-ItemProperty $EdgeKey -Name AllowEdgeSwipe
            Write-Host "Edge swipes allowed again (after a restart)."
        }
    }
    Write-Host "Power settings were left as they are. To let the PC sleep again: Settings > System > Power."
    exit 0
}

if (-not (Test-Path $Launcher)) {
    throw "No launcher at $Launcher. Install the game first (install.ps1), or give -InstallDir."
}

# 1. The scheduled task: at logon of the kiosk account, the launcher, hidden,
#    with no time limit, never two at once.
$action = New-ScheduledTaskAction -Execute "powershell.exe" `
    -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$Launcher`" -HangSeconds $HangSeconds" `
    -WorkingDirectory $InstallDir
$trigger = New-ScheduledTaskTrigger -AtLogOn -User $KioskUser
$principal = New-ScheduledTaskPrincipal -UserId $KioskUser -LogonType Interactive -RunLevel Limited
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit (New-TimeSpan -Seconds 0) -MultipleInstances IgnoreNew
if ($PSCmdlet.ShouldProcess($TaskName, "Register scheduled task (at logon of $KioskUser, runs $Launcher)")) {
    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal `
        -Settings $settings -Description "Starts Dark Sector at logon and keeps it running (DarkSectorKiosk.ps1)." -Force | Out-Null
    Write-Host "Scheduled task '$TaskName': runs the game at logon of $KioskUser (freeze limit $HangSeconds s)."
}

# 2. Never sleep, hibernate or turn the screen off on mains power.
$powerSet = $false
foreach ($setting in "standby-timeout-ac", "hibernate-timeout-ac", "monitor-timeout-ac") {
    if ($PSCmdlet.ShouldProcess("powercfg $setting", "Set to 0 (never)")) {
        powercfg /change $setting 0
        $powerSet = $true
    }
}
if ($powerSet) { Write-Host "Power: sleep, hibernate and screen-off set to never on mains power." }

# A short press of the PC's power button shuts Windows down cleanly (the
# operator manual's way to turn the kiosk off). 3 = shut down.
if ($PSCmdlet.ShouldProcess("power button (mains)", "Set to shut down")) {
    powercfg /setacvalueindex SCHEME_CURRENT SUB_BUTTONS PBUTTONACTION 3
    powercfg /setactive SCHEME_CURRENT
    Write-Host "Power button: shuts the PC down."
}

# 3. No edge swipes over the game (takes effect after a restart).
if ($PSCmdlet.ShouldProcess("$EdgeKey\AllowEdgeSwipe", "Set to 0")) {
    New-Item -Path $EdgeKey -Force | Out-Null
    New-ItemProperty -Path $EdgeKey -Name AllowEdgeSwipe -PropertyType DWord -Value 0 -Force | Out-Null
    Write-Host "Edge swipes off (after a restart)."
}

Write-Host ""
Write-Host "Still to do by hand (KIOSK_SETUP.md):"
Write-Host "  - sign $KioskUser in automatically (Sysinternals Autologon, or netplwiz);"
Write-Host "  - the lockdown policies for the $KioskUser account;"
Write-Host "  - restart the PC and check the game comes up on its own."
