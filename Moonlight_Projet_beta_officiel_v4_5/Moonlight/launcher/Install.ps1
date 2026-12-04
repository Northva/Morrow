# Installe Moonlight dans Program Files comme une vraie application Windows
param([Parameter(Mandatory)][string]$Source)
$ErrorActionPreference = 'Stop'
$name   = 'Moonlight'
$target = Join-Path $env:ProgramFiles $name
$exe    = Join-Path $target 'Moonlight.exe'

# Ferme Moonlight s'il tourne, sinon les fichiers sont verrouilles
Get-Process Moonlight -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Milliseconds 500

Write-Host "Copie vers $target ..."
if (Test-Path $target) { Remove-Item $target -Recurse -Force }
New-Item -ItemType Directory $target -Force | Out-Null
Copy-Item (Join-Path $Source '*') $target -Recurse -Force

# Desinstalleur
$un = Join-Path $target 'Uninstall.ps1'
@'
$ErrorActionPreference = 'SilentlyContinue'
Get-Process Moonlight | Stop-Process -Force
Remove-Item "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Moonlight.lnk" -Force
Remove-Item "$env:PUBLIC\Desktop\Moonlight.lnk" -Force
Remove-Item 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Moonlight' -Recurse -Force
$dir = Join-Path $env:ProgramFiles 'Moonlight'
# Supprime le dossier apres la fin de ce script
Start-Process cmd.exe -ArgumentList "/c timeout /t 2 >nul & rmdir /s /q `"$dir`"" -WindowStyle Hidden
Write-Host 'Moonlight a ete desinstalle. Vos instances et mondes (dans %APPDATA%\.moonlight) sont conserves.'
'@ | Set-Content $un -Encoding UTF8

# Raccourcis (menu Demarrer + bureau)
$sh = New-Object -ComObject WScript.Shell
foreach ($p in @("$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Moonlight.lnk", "$env:PUBLIC\Desktop\Moonlight.lnk")) {
  $l = $sh.CreateShortcut($p); $l.TargetPath = $exe; $l.WorkingDirectory = $target
  $l.IconLocation = (Join-Path $target 'app\moonlight.ico'); $l.Description = 'Lanceur Minecraft Moonlight'; $l.Save()
}

# Entree dans "Applications installees" / "Programmes et fonctionnalites"
$k = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Moonlight'
New-Item $k -Force | Out-Null
$size = [int]((Get-ChildItem $target -Recurse -File | Measure-Object Length -Sum).Sum / 1KB)
$vals = @{
  DisplayName = 'Moonlight'; DisplayVersion = '2.0 beta'; Publisher = 'Moonlight'
  InstallLocation = $target; DisplayIcon = (Join-Path $target 'app\moonlight.ico')
  UninstallString = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$un`""
}
foreach ($n in $vals.Keys) { New-ItemProperty $k -Name $n -Value $vals[$n] -Force | Out-Null }
New-ItemProperty $k -Name EstimatedSize -Value $size -PropertyType DWord -Force | Out-Null
New-ItemProperty $k -Name NoModify -Value 1 -PropertyType DWord -Force | Out-Null
New-ItemProperty $k -Name NoRepair -Value 1 -PropertyType DWord -Force | Out-Null

Write-Host ''
Write-Host 'Moonlight est installe.' -ForegroundColor Green
Write-Host "  Programme : $exe"
Write-Host '  Raccourcis : menu Demarrer et bureau'
Write-Host '  Desinstallation : Parametres > Applications installees > Moonlight'
