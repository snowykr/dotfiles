@echo off
setlocal EnableExtensions DisableDelayedExpansion
set "ERRORLEVEL="
powershell.exe -NoProfile -File "%~dp0gjcdev.ps1" %*
exit /b %ERRORLEVEL%
