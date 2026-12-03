@echo off
setlocal
powershell.exe -NoLogo -NoProfile -File "%~dp0Validate-And-Submit-AetherPlugin.ps1"
if errorlevel 1 echo Operation incomplete. Local output retained.
pause
