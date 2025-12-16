' =========================================================
' Invisible PowerShell launcher (VBScript)
' =========================================================
'
' Purpose:
' This script launches PowerShell in a completely invisible way.
' It is used as an indirection layer by Task Scheduler to avoid
' any console window flashing on execution.
'
' Why VBScript:
' - wscript.exe is a GUI host (not a console host)
' - it guarantees zero visible window
' - it is fully native to Windows (no external dependency)
'


' Create a WScript.Shell object used to execute external commands
Dim shell, cmd
Set shell = CreateObject("WScript.Shell")


' Build the PowerShell command line
'
' Key points:
' - Explicitly call the 64-bit PowerShell executable
' - Disable profile loading for predictability
' - Bypass execution policy (safe here, controlled script)
' - Force STA mode (required for COM / DesktopWallpaper API)
' - Resolve Apply-Wallpapers.ps1 relative to this VBS file
'
' Using ScriptFullName allows the whole project directory
' to be moved anywhere without breaking paths.
cmd = """C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe""" & _
      " -NoProfile -ExecutionPolicy Bypass -STA -File """ & _
      CreateObject("Scripting.FileSystemObject").GetParentFolderName(WScript.ScriptFullName) & _
      "\Apply-Wallpapers.ps1"""


' Execute the command:
' - windowStyle = 0  -> completely hidden window
' - waitOnReturn = False -> non-blocking execution
'
' This guarantees that:
' - no console window is ever shown
' - Task Scheduler remains responsive
shell.Run cmd, 0, False
