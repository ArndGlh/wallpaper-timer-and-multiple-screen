# Enforce strict, predictable PowerShell behavior.
Set-StrictMode -Version Latest

# This module must run under 64-bit PowerShell:
# - The COM / interop layer is 64-bit on typical Windows installs
# - 32-bit PowerShell can lead to COM registration issues (Class not registered)
if ([IntPtr]::Size -ne 8) {
    throw "Ce module nécessite PowerShell 64-bit."
}

# =========================================================
# C# interop layer (compiled at runtime via Add-Type)
# =========================================================
# Why this exists:
# - The Windows multi-monitor wallpaper API is exposed via a COM interface (IDesktopWallpaper).
# - PowerShell cannot reliably call methods on IUnknown-based COM interfaces directly.
# - We compile a small C# wrapper that talks to COM and exposes .NET-friendly methods.
Add-Type -Language CSharp -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

namespace WallpaperInterop
{
    // Wallpaper positioning mode (maps to Windows desktop wallpaper positions).
    // We primarily use FILL for a "modern" look similar to Windows settings.
    public enum DESKTOP_WALLPAPER_POSITION
    {
        CENTER = 0,
        TILE = 1,
        STRETCH = 2,
        FIT = 3,
        FILL = 4,
        SPAN = 5
    }

    // RECT structure used by the COM interface (monitor bounds).
    // Included for completeness because the COM interface exposes GetMonitorRECT.
    [StructLayout(LayoutKind.Sequential)]
    public struct RECT
    {
        public int left, top, right, bottom;
    }

    // COM interface definition for IDesktopWallpaper.
    //
    // IMPORTANT:
    // - This is an IUnknown-based interface (not IDispatch).
    // - Method order and signatures must match the COM vtable exactly.
    // - If the interface definition is wrong, you get cast errors or runtime crashes.
    [ComImport]
    [Guid("B92B56A9-8B55-4E14-9A89-0199BBB6F93B")]
    [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IDesktopWallpaper
    {
        void SetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitorID,
                          [MarshalAs(UnmanagedType.LPWStr)] string wallpaper);

        [return: MarshalAs(UnmanagedType.LPWStr)]
        string GetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitorID);

        [return: MarshalAs(UnmanagedType.LPWStr)]
        string GetMonitorDevicePathAt(uint monitorIndex);

        uint GetMonitorDevicePathCount();

        void GetMonitorRECT([MarshalAs(UnmanagedType.LPWStr)] string monitorID, out RECT displayRect);

        void SetBackgroundColor(uint color);

        uint GetBackgroundColor();

        void SetPosition(DESKTOP_WALLPAPER_POSITION position);

        DESKTOP_WALLPAPER_POSITION GetPosition();

        void SetSlideshow(IntPtr items);

        IntPtr GetSlideshow();

        void SetSlideshowOptions(uint options, uint slideshowTick);

        void GetSlideshowOptions(out uint options, out uint slideshowTick);

        void AdvanceSlideshow([MarshalAs(UnmanagedType.LPWStr)] string monitorID, uint direction);

        void GetStatus(out uint state);

        void Enable([MarshalAs(UnmanagedType.Bool)] bool enable);
    }

    // Small .NET wrapper used by PowerShell.
    // This isolates COM calls inside C#, so PowerShell only deals with normal .NET methods.
    public class DesktopWallpaperWrapper
    {
        private readonly IDesktopWallpaper _dw;

        public DesktopWallpaperWrapper()
        {
            // CLSID for DesktopWallpaper COM class:
            // {C2CF3110-460E-4FC1-B9D0-8A1C0C9CC4BD}
            // This is the class implementing IDesktopWallpaper.
            Guid clsid = new Guid("C2CF3110-460E-4FC1-B9D0-8A1C0C9CC4BD");

            // Load COM type and instantiate it.
            // throwOnError = true to fail early if the component isn't available.
            Type t = Type.GetTypeFromCLSID(clsid, true);

            // Cast to IDesktopWallpaper. If the COM interface definition is incorrect,
            // this cast is one of the first places where it fails.
            _dw = (IDesktopWallpaper)Activator.CreateInstance(t);
        }

        // Returns the number of monitors known by the DesktopWallpaper API.
        public uint GetMonitorCount()
        {
            return _dw.GetMonitorDevicePathCount();
        }

        // Returns the device path (monitor ID) for a given index.
        // This ID is what Windows uses internally to address a specific monitor.
        public string GetMonitorId(uint index)
        {
            return _dw.GetMonitorDevicePathAt(index);
        }

        // Sets the global wallpaper positioning mode to Fill.
        // Note: This affects wallpaper rendering behavior globally.
        public void SetFillPosition()
        {
            _dw.SetPosition(DESKTOP_WALLPAPER_POSITION.FILL);
        }

        // Sets wallpaper for a specific monitor index.
        // The COM API itself requires a monitor ID, so we resolve it first.
        public void SetWallpaperByIndex(uint index, string fullPath)
        {
            string id = _dw.GetMonitorDevicePathAt(index);
            _dw.SetWallpaper(id, fullPath);
        }
    }
}
"@

# =========================================================
# PowerShell-facing functions
# =========================================================

function New-DesktopWallpaperClient {
    # Creates a new wrapper instance.
    # We create a fresh instance per call to keep things simple and avoid
    # stale COM references when called repeatedly by Task Scheduler.
    try {
        return New-Object WallpaperInterop.DesktopWallpaperWrapper
    }
    catch {
        # Fail with a clear message so troubleshooting via Task Scheduler is possible.
        throw "Impossible d'initialiser IDesktopWallpaper via wrapper. Détails: $($_.Exception.Message)"
    }
}

function Get-Monitors {
    # Enumerates monitors as seen by IDesktopWallpaper.
    # Useful for verifying monitor indices (0, 1, ...) match the physical monitors.
    $client = New-DesktopWallpaperClient
    $count = $client.GetMonitorCount()

    $list = @()
    for ($i = 0; $i -lt $count; $i++) {
        $list += [pscustomobject]@{
            Index     = $i
            MonitorId = $client.GetMonitorId([uint32]$i)
        }
    }
    return $list
}

function Set-MonitorWallpaper {
    param(
        # Monitor index (0-based) as returned by Get-Monitors
        [Parameter(Mandatory)][int]$MonitorIndex,

        # Path to the wallpaper image file
        [Parameter(Mandatory)][string]$ImagePath
    )

    # Fail fast if the file does not exist.
    # This is critical in automation contexts to avoid "silent no-op".
    if (-not (Test-Path -LiteralPath $ImagePath)) {
        throw "Image introuvable: $ImagePath"
    }

    $client = New-DesktopWallpaperClient

    # Sets wallpaper position mode (global) to Fill.
    $client.SetFillPosition()

    # Resolve to an absolute path before passing to COM.
    # COM calls are much more reliable with fully-qualified paths.
    $full = (Resolve-Path -LiteralPath $ImagePath).Path

    # Apply wallpaper to the requested monitor.
    $client.SetWallpaperByIndex([uint32]$MonitorIndex, $full)
}

# Export only the public module API.
# Everything else stays internal to the module.
Export-ModuleMember -Function Get-Monitors, Set-MonitorWallpaper
