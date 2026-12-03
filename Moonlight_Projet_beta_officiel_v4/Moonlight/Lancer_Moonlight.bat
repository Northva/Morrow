@echo off
rem Lance Moonlight sans le compiler (utile pour tester apres une modification).
start "" powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0app\Moonlight.ps1"
exit /b
