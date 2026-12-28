@echo off
setlocal
powershell.exe -NoProfile -File "%~dp0migrate_repo.ps1"
exit /b %ERRORLEVEL%
