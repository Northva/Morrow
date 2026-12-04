@echo off
rem --- Moonlight se lance avec les droits administrateur ---
net session >nul 2>&1
if errorlevel 1 (
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)
rem Lance Moonlight sans le compiler (utile pour tester apres une modification).
start "" powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0app\Moonlight.ps1"
exit /b
