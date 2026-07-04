@echo off
REM ====================================================================
REM  Claude config -> Google Drive sync : one-click launcher (beginner)
REM  Double-click this file. It runs scripts\setup.ps1 (Korean prompts).
REM ====================================================================
setlocal
chcp 65001 >nul
set "HERE=%~dp0"
echo.
echo   Starting Claude config cloud-sync setup...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%scripts\setup.ps1" %*
echo.
echo   Press any key to close this window.
pause >nul
endlocal
