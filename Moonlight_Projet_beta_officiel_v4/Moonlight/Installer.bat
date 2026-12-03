@echo off
setlocal
cd /d "%~dp0"
title Moonlight - Installation

rem --- Demande les droits administrateur (necessaire pour ecrire dans Program Files) ---
net session >nul 2>&1
if errorlevel 1 (
  echo Demande des droits administrateur...
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)

rem --- Cree l'application si ce n'est pas deja fait ---
if not exist "dist\Moonlight\Moonlight.exe" call "%~dp0Build.bat" /silent
if not exist "dist\Moonlight\Moonlight.exe" (
  echo [ERREUR] Moonlight.exe n'a pas pu etre cree.
  pause
  exit /b 1
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0launcher\Install.ps1" -Source "%~dp0dist\Moonlight"
echo.
pause
