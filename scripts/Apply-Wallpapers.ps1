# Enforces strict PowerShell behavior:
# - No use of uninitialized variables
# - More predictable runtime errors
Set-StrictMode -Version Latest

# Any error should immediately stop execution.
# This is critical when running from Task Scheduler,
# otherwise silent failures are very hard to debug.
$ErrorActionPreference = "Stop"


# ===============================
# Project paths resolution
# ===============================

# Resolve the project root dynamically based on the script location.
# This allows the whole project to be moved anywhere on disk
# without breaking relative paths.
$Root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)

# Directory containing per-monitor JSON configuration files
$ConfigDir = Join-Path $Root "config"

# Directory used to persist execution state (last applied wallpaper)
# This avoids reapplying the same wallpaper every minute.
$StateDir  = Join-Path $Root "state"


# ===============================
# Import wallpaper helper module
# ===============================

# Import the DesktopWallpaper module that wraps the Windows COM API
# (IDesktopWallpaper) and exposes:
# - Get-Monitors
# - Set-MonitorWallpaper
Import-Module (Join-Path $Root "scripts/DesktopWallpaper.psm1") -Force


# ===============================
# Utility functions
# ===============================

function Ensure-Dir([string]$Path) {
    # Creates a directory if it does not exist.
    # Used to ensure the state directory is always available.
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Path $Path | Out-Null
    }
}

function Parse-HHMM([string]$hhmm) {
    # Parses a time string in strict 24h format "HH:mm"
    # and returns a TimeSpan.
    # Example: "14:30" -> 14 hours, 30 minutes
    return [TimeSpan]::ParseExact($hhmm, "hh\:mm", $null)
}

function Is-TimeInRange([TimeSpan]$now, [TimeSpan]$start, [TimeSpan]$end) {
    # Checks whether the current time falls inside a time range.
    # This implementation explicitly supports ranges crossing midnight.
    #
    # Examples:
    # - 14:00 -> 18:00 (normal range)
    # - 23:00 -> 02:00 (crosses midnight)
    if ($start -le $end) {
        return ($now -ge $start -and $now -le $end)
    } else {
        return ($now -ge $start -or $now -le $end)
    }
}

function Pick-RuleForNow($config, [datetime]$now) {
    # Iterates through all schedule rules of a monitor
    # and returns the rule matching the current time.
    # Only one rule should match at any given time.
    $t = $now.TimeOfDay

    foreach ($rule in $config.Schedule) {
        $start = Parse-HHMM $rule.Start
        $end   = Parse-HHMM $rule.End
        if (Is-TimeInRange -now $t -start $start -end $end) {
            return $rule
        }
    }

    # No matching rule found
    return $null
}

function Read-State([string]$stateFile) {
    # Reads the persisted state file for a monitor.
    # The state represents the last wallpaper applied,
    # allowing the script to be idempotent.
    if (Test-Path -LiteralPath $stateFile) {
        try {
            return (Get-Content -LiteralPath $stateFile -Raw | ConvertFrom-Json)
        }
        catch {
            # Corrupted or unreadable state -> ignore and recreate
            return $null
        }
    }
    return $null
}

function Write-State([string]$stateFile, $obj) {
    # Persists the last applied wallpaper state as JSON.
    # This prevents unnecessary reapplication on each run.
    $obj | ConvertTo-Json -Depth 8 |
        Set-Content -LiteralPath $stateFile -Encoding UTF8
}


# Ensure the state directory exists before continuing
Ensure-Dir $StateDir


# ===============================
# Load configuration files
# ===============================

# Load all JSON config files (one per monitor).
# Sorting ensures deterministic behavior.
$configFiles = Get-ChildItem -LiteralPath $ConfigDir -Filter "*.json" | Sort-Object Name

if (-not $configFiles) {
    throw "No configuration files found in $ConfigDir"
}

# Capture current date/time once for consistency
$now = Get-Date


# ===============================
# Main execution loop
# ===============================

foreach ($file in $configFiles) {

    # Load and parse the monitor configuration
    $cfg = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json

    # Each config MUST define a MonitorIndex
    if ($null -eq $cfg.MonitorIndex) {
        throw "Invalid config ($($file.Name)): missing 'MonitorIndex'"
    }

    # Determine which rule applies for the current time
    $rule = Pick-RuleForNow -config $cfg -now $now
    if ($null -eq $rule) {
        # No matching rule: do nothing for this monitor
        continue
    }

    # Resolve the wallpaper image path
    $imgRel  = $rule.Image
    $imgPath = Join-Path $Root $imgRel

    # State file is per monitor index
    $stateFile = Join-Path $StateDir ("monitor-{0}.state.json" -f $cfg.MonitorIndex)
    $state = Read-State $stateFile

    # Check whether the same wallpaper is already applied
    # for the same time range.
    $already = $false
    if ($state -and $state.Image -and $state.Start -and $state.End) {
        if (
            $state.Image -eq $imgRel -and
            $state.Start -eq $rule.Start -and
            $state.End   -eq $rule.End
        ) {
            $already = $true
        }
    }

    # Apply wallpaper only if something actually changed
    if (-not $already) {

        # Core action: set wallpaper for a specific monitor
        Set-MonitorWallpaper `
            -MonitorIndex ([int]$cfg.MonitorIndex) `
            -ImagePath   $imgPath

        # Persist the applied state
        $newState = [pscustomobject]@{
            AppliedAt   = $now.ToString("s")
            MonitorIndex = [int]$cfg.MonitorIndex
            Start       = $rule.Start
            End         = $rule.End
            Image       = $imgRel
        }

        Write-State $stateFile $newState
    }
}
