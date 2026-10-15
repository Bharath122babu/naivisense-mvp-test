@echo off
setlocal
cd /d "%~dp0"
where py >nul 2>&1
if %errorlevel%==0 (
  py -3 tools\run_local.py --no-build
) else (
  python tools\run_local.py --no-build
)
pause
endlocal
