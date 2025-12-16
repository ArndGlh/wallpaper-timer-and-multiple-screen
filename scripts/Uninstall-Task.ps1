# Enforce strict PowerShell behavior.
# This avoids subtle bugs and ensures predictable execution.
Set-StrictMode -Version Latest

# Any error should immediately stop execution.
# For uninstall scripts, failing fast is preferable to partial cleanup.
$ErrorActionPreference = "Stop"


# ===============================
# Task metadata
# ===============================

# Name of the scheduled task to remove.
# Must exactly match the name used during installation.
$TaskName = "WallpaperScheduler"


# ===============================
# Task removal
# ===============================

# Unregister (delete) the scheduled task without prompting for confirmation.
# This completely removes the automation from the system.
#
# Note:
# - If the task does not exist, this will throw an error.
# - This is intentional: it makes failures explicit and easier to diagnose.
Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false


# ===============================
# Final feedback
# ===============================

# Inform the user that the task has been successfully removed.
Write-Host "Scheduled task removed successfully: $TaskName"
