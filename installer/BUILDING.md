# Building the Installer (Inno Setup)

This repository can be distributed to non-technical users as a single Windows installer using **Inno Setup**.

## Prerequisites
- Inno Setup 6 (free): https://jrsoftware.org/isinfo.php

## Build steps
1. Clone the repository
2. Create an `installer/` folder at the repo root (or keep the one from this pack)
3. Open `installer/WallpaperScheduler.iss` in Inno Setup
4. Ensure the `[Files]` section `Source:` paths match your repo layout (the default assumes `installer/` is inside the repo root)
5. Click **Build > Compile**

## What the installer does
- Installs to `%LOCALAPPDATA%\WallpaperScheduler` (per-user, no admin)
- Detects the number of monitors
- Shows one configuration page per monitor:
  - A table of rows (1..24)
  - Start/End (HH:mm) + Image picker per row
  - Default 24 rows are prefilled (01:00-01:59 ... 23:00-23:59, then 00:00-00:59)
  - Users can remove rows (min 1) and re-add them (max 24)
- Copies selected images into `images/monitor-N/`
- Generates `config/monitor-N.json` and `config/settings.json`
- Registers the scheduled task silently
- Uninstaller removes the scheduled task silently

## Notes
- Times are validated as strict `HH:mm` (24h)
- Each remaining row must have an image path
