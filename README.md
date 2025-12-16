# Wallpaper Scheduler (Windows – Multi-Monitor – Hour-Based)

A lightweight, dependency-free Windows solution to automatically change wallpapers **per monitor**, **based on the current hour**, with **zero visible windows** and full Task Scheduler integration.

This project is designed to be:

- robust
- silent
- portable
- easy to back up
- easy to understand and modify

---

## Features

- True multi-monitor wallpaper support
- Hour-based scheduling (`HH:mm → HH:mm`)
- Supports schedules that cross midnight
- Zero visible PowerShell windows (no flashing)
- No third-party software
- No background service
- Fully portable (relative paths everywhere)
- Resilient to reboot / sleep / missed executions

---

## How It Works (High-Level)

1. A **Windows Scheduled Task** runs every minute
2. The task launches a **VBScript** (GUI host → no console)
3. The VBScript launches PowerShell **invisible**
4. PowerShell:
   - reads the current time
   - finds the matching rule per monitor
   - applies the wallpaper **only if it changed**
   - stores state to avoid unnecessary re-application

The system is **state-based**, not event-based:

> At any time, the wallpaper always reflects the _current hour_.

---

## Project Structure

```
wallpaper-scheduler/
│
├── config/
│   ├── monitor-1.json
│   └── monitor-2.json
│
├── images/
│   ├── monitor-1/
│   └── monitor-2/
│
├── scripts/
│   ├── Apply-Wallpapers.ps1
│   ├── DesktopWallpaper.psm1
│   ├── Install-Task.ps1
│   ├── Uninstall-Task.ps1
│   └── Run-WallpaperScheduler.vbs
│
├── state/                  # auto-created at runtime
│
└── README.md
```

---

## Requirements

- Windows 10 / Windows 11
- PowerShell **64-bit** (Windows PowerShell 5.1 is sufficient)
- Multi-monitor setup
- User account with Task Scheduler access

No administrator privileges required for normal operation.

---

## Configuration

### One JSON file per monitor

Each monitor has its own configuration file in `config/`.

Example: `config/monitor-1.json`

```json
{
  "MonitorIndex": 0,
  "Schedule": [
    { "Start": "14:00", "End": "14:59", "Image": "images/monitor-1/right 14h.png" },
    { "Start": "15:00", "End": "15:59", "Image": "images/monitor-1/right 15h.png" }
  ]
}
```

### Configuration rules

- `MonitorIndex` is **0-based**
- Time format is **24h `HH:mm`**
- `Start` and `End` are **inclusive**
- Image paths are **relative to the project root**
- Time ranges may cross midnight (e.g. `23:00 → 02:00`)
- Only one rule should match at a given time

---

## Installation

### 1) Manual test (recommended)

From the project root:

```powershell
powershell -STA -NoProfile -ExecutionPolicy Bypass -File .\scripts\Apply-Wallpapers.ps1
```

If wallpapers change correctly, continue.

### 2) Install the scheduled task

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\Install-Task.ps1
```

This will:

- create a scheduled task named `WallpaperScheduler`
- run every minute
- run completely silently (no visible window)
- execute under the current user context

---

## Uninstall

To remove the automation completely:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\Uninstall-Task.ps1
```

Only the scheduled task is removed.
No files are deleted.

---

## The `state/` Directory

The `state/` directory stores the **last applied wallpaper per monitor**.

Purpose:

- avoid reapplying the same wallpaper every minute
- reduce unnecessary COM calls
- keep execution fast and idempotent

Notes:

- created automatically
- safe to delete (it will be recreated)

---

## Why VBScript Is Used

Windows Task Scheduler + PowerShell **cannot reliably guarantee zero window flashes**, even with `-WindowStyle Hidden`.

Solution:

- Task Scheduler launches `wscript.exe` (GUI host)
- VBScript launches PowerShell invisibly

This approach is:

- 100% native Windows
- extremely reliable
- commonly used for silent automation

---

## Design Philosophy

- No services
- No background daemons
- No polling loops
- No global state dependencies
- Fully deterministic behavior

At any moment:

> Current hour → correct wallpaper

---

## Troubleshooting

### Wallpapers do not change

- Run `Apply-Wallpapers.ps1` manually
- Verify image paths exist
- Verify monitor indices using:

```powershell
Import-Module .\scripts\DesktopWallpaper.psm1
Get-Monitors
```

### Task exists but nothing happens

```powershell
Get-ScheduledTaskInfo -TaskName "WallpaperScheduler"
```

Check:

- `LastRunTime`
- `LastTaskResult` (should be `0`)

---

## License

Choose one:

- MIT (recommended)
- Apache 2.0
- GPLv3

(No license included by default.)

---

## Final Notes

This project is intentionally simple and explicit.

It favors:

- predictability over cleverness
- state-based logic over event-based triggers
- native Windows tooling over external dependencies
