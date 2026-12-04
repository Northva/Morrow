@echo off
setlocal
cd /d "%~dp0"
title Moonlight - Publier une mise a jour
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Publish-Update.ps1"
echo.
pause
