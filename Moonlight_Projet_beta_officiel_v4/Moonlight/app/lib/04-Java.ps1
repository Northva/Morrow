# =============================================================
# Java
# Installation automatique de Java (Adoptium)
# =============================================================

# ---------- Java automatique ----------
function Find-Java($dir) { Get-ChildItem $dir -Recurse -Filter javaw.exe -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName }
function Ensure-Java($major) {
  $dir = Join-Path $ROOT "runtime\java-$major"
  $exe = $null; if (Test-Path $dir) { $exe = Find-Java $dir }
  if ($exe) { return $exe }
  New-Item -ItemType Directory $dir -Force | Out-Null
  $arch = if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { 'aarch64' } else { 'x64' }
  $zip = Join-Path $dir 'java.zip'
  Log "Téléchargement de Java $major…"
  Get-File "https://api.adoptium.net/v3/binary/latest/$major/ga/windows/$arch/jre/hotspot/normal/eclipse" $zip
  Log "Installation de Java $major…"
  try { [IO.Compression.ZipFile]::ExtractToDirectory($zip, $dir) }
  catch { Remove-Item $dir -Recurse -Force -ErrorAction SilentlyContinue; throw ('Installation de Java impossible : ' + $_.Exception.Message) }
  Remove-Item $zip -Force -ErrorAction SilentlyContinue
  $exe = Find-Java $dir
  if (-not $exe) { throw "Impossible d'installer Java $major." }
  $exe
}
