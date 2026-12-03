@echo off
setlocal
powershell.exe -NoLogo -NoProfile -File "%~dp0Validate-AetherPlugin.ps1"
if errorlevel 1 echo Validation failed. Check the messages above.
pause
