@echo off
powershell.exe -NoProfile -File "%~dp0gjcdev.ps1" %*
exit /b %ERRORLEVEL%
