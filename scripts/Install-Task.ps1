# Enforce strict PowerShell behavior for predictable execution.
Set-StrictMode -Version Latest

# Any error must immediately stop execution.
# This is critical for installation scripts: partial task creation is worse than a hard failure.
$ErrorActionPreference = "Stop"


# ===============================
# Task metadata
# ===============================

# Name of the scheduled task as it will appear in Task Scheduler
$TaskName = "WallpaperScheduler"


# ===============================
# Project path resolution
# ===============================

# Resolve project root dynamically from the script location.
# This makes the repository fully portable (no hardcoded paths).
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)

# Path to the VBScript launcher responsible for running PowerShell invisibly
$VbsScript = Join-Path $Root "scripts\Run-WallpaperScheduler.vbs"

# Fail early if the VBS launcher is missing.
# Without it, PowerShell would flash a console window.
if (-not (Test-Path -LiteralPath $VbsScript)) {
    throw "Script VBS introuvable: $VbsScript"
}


# ===============================
# Task action
# ===============================

# The task launches wscript.exe instead of powershell.exe directly.
#
# Why:
# - wscript.exe is a GUI host (not a console application)
# - it guarantees ZERO visible window
# - it completely avoids the PowerShell console "flash" issue
#
# The VBS script itself then launches PowerShell invisibly.
$action = New-ScheduledTaskAction `
    -Execute "C:\Windows\System32\wscript.exe" `
    -Argument "`"$VbsScript`""


# ===============================
# Task trigger
# ===============================

# Single trigger that:
# - starts once (shortly after installation)
# - then repeats every minute
# - for a very long duration (~20 years)
#
# This avoids relying on exact clock events and ensures
# the correct wallpaper is always applied for the current hour.
$trigger = New-ScheduledTaskTrigger `
    -Once `
    -At (Get-Date).AddMinutes(1) `
    -RepetitionInterval (New-TimeSpan -Minutes 1) `
    -RepetitionDuration (New-TimeSpan -Days 7300)


# ===============================
# Task settings
# ===============================

# Settings tuned for a background, low-impact automation task:
# - Hidden: task does not appear in UI notifications
# - StartWhenAvailable: runs as soon as possible after sleep/reboot
# - Battery options: do not block execution on laptops
# - ExecutionTimeLimit: safety guard against hung executions
$settings = New-ScheduledTaskSettingsSet `
    -Hidden `
    -StartWhenAvailable `
    -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit (New-TimeSpan -Minutes 2)


# ===============================
# Task security context
# ===============================

# Run under the current user context:
# - Interactive: task runs only when the user is logged in
# - Limited: no elevation / no admin privileges required
#
# This is required because desktop wallpaper is a per-user setting.
$principal = New-ScheduledTaskPrincipal `
    -UserId $env:USERNAME `
    -LogonType Interactive `
    -RunLevel Limited


# ===============================
# Task registration
# ===============================

# Remove any existing task with the same name to ensure idempotent installation.
# This allows the script to be safely re-run after updates.
try {
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
} catch {
    # Ignore errors if the task does not exist
}

# Register the scheduled task with all components defined above.
Register-ScheduledTask `
    -TaskName $TaskName `
    -Action $action `
    -Trigger $trigger `
    -Settings $settings `
    -Principal $principal | Out-Null


# ===============================
# Finalization
# ===============================

# Inform the user and trigger an immediate run for validation.
Write-Host "Task installed successfully (zero window guaranteed): $TaskName"

# Manual start ensures everything is wired correctly.
Start-ScheduledTask -TaskName $TaskName
