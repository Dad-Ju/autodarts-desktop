@echo off
setlocal
cd /d "%~dp0"

echo Starting Autodarts Windows ISO builder...
echo Repo: %CD%
echo.

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0iso\windows\Build-AutodartsIso.ps1" -Gui
set "rc=%ERRORLEVEL%"

if not "%rc%"=="0" (
  echo.
  echo Builder exited with code %rc%.
  echo Keep this window open for troubleshooting.
  pause
)

exit /b %rc%
