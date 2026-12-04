@echo off
setlocal
cd /d "%~dp0"
title Moonlight - Creation de l'application

rem --- Compilateur C# integre a Windows (aucune installation necessaire) ---
set "CSC=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if not exist "%CSC%" set "CSC=%WINDIR%\Microsoft.NET\Framework\v4.0.30319\csc.exe"
if not exist "%CSC%" (
  echo [ERREUR] Compilateur .NET Framework 4 introuvable.
  if not "%~1"=="/silent" pause
  exit /b 1
)

rem --- WebView2 : la fenetre integree de Moonlight (telecharge une seule fois, garde dans build\webview2) ---
set "WV=build\webview2"
if not exist "%WV%\Microsoft.Web.WebView2.WinForms.dll" (
  echo Telechargement de WebView2 ^(fenetre integree^) ...
  powershell -NoProfile -ExecutionPolicy Bypass -File "launcher\get-webview2.ps1" -Dest "%WV%"
)
set "WVDEF="
set "WVREF="
if exist "%WV%\Microsoft.Web.WebView2.WinForms.dll" (
  set "WVDEF=/define:WEBVIEW2"
  set "WVREF=/reference:%WV%\Microsoft.Web.WebView2.Core.dll /reference:%WV%\Microsoft.Web.WebView2.WinForms.dll"
) else (
  echo.
  echo [ATTENTION] WebView2 n'a pas pu etre telecharge ^(Internet ?^).
  echo             Moonlight s'ouvrira dans une fenetre Edge au lieu de sa propre fenetre.
  echo.
)

set "OUT=dist\Moonlight"
if exist dist rmdir /s /q dist
mkdir "%OUT%"

set "ICON="
if exist "app\moonlight.ico" set "ICON=/win32icon:app\moonlight.ico"
rem --- Moonlight.exe demande les droits administrateur (manifeste) ---
set "MANIF=/win32manifest:launcher\Moonlight.manifest"

echo Compilation de Moonlight.exe ...
"%CSC%" /nologo /target:winexe /optimize+ %WVDEF% /out:"%OUT%\Moonlight.exe" %ICON% %MANIF% /reference:System.Windows.Forms.dll /reference:System.Drawing.dll %WVREF% launcher\Launcher.cs
if errorlevel 1 (
  echo [ERREUR] La compilation a echoue.
  if not "%~1"=="/silent" pause
  exit /b 1
)

echo Copie des fichiers de l'application ...
xcopy /e /i /y /q "app" "%OUT%\app" >nul
if exist "%WV%\Microsoft.Web.WebView2.WinForms.dll" xcopy /e /y /q "%WV%\*" "%OUT%\" >nul

if "%~1"=="/silent" goto :fin
echo Creation de l'archive ZIP ...
powershell -NoProfile -Command "Compress-Archive -Path '%OUT%' -DestinationPath 'dist\Moonlight.zip' -Force"

echo.
:fin
echo Termine !
echo   Application : dist\Moonlight\Moonlight.exe
echo   Archive     : dist\Moonlight.zip   (a partager ou a copier ou tu veux)
echo.
if not "%~1"=="/silent" pause
