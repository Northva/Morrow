# =============================================================
# Settings
# Memoire de l'application : theme, RAM, derniere version, derniere instance...
# Fichier : %APPDATA%\.moonlight\settings.json
# =============================================================

function Read-Settings {
  $f = Join-Path $ROOT 'settings.json'; $h = @{}
  if (Test-Path $f) {
    try {
      $o = [IO.File]::ReadAllText($f, [Text.Encoding]::UTF8) | ConvertFrom-Json
      if ($o) { foreach ($pr in $o.PSObject.Properties) { $h[$pr.Name] = $pr.Value } }
    } catch {}
  }
  return $h
}
function Save-Settings($b) {
  $h = Read-Settings
  foreach ($pr in $b.PSObject.Properties) {
    $k = $pr.Name; $v = $pr.Value
    if ($k -eq 'ram') { $h[$k] = [Math]::Min(32, [Math]::Max(1, [int]$v)) }
    elseif ($k -eq 'theme') { if ($v -eq 'light' -or $v -eq 'dark') { $h[$k] = [string]$v } }
    elseif ($k -eq 'version') { $h[$k] = [string]$v }
    elseif ($k -eq 'instance') { if ($null -eq $v -or ([string]$v) -match '^[0-9a-f]+$') { $h[$k] = $v } }
    elseif ($k -eq 'welcomed') { $h[$k] = [bool]$v }
    elseif ($k -eq 'wallpaper') { if (([string]$v) -match '^(none|file|preset:[a-z0-9-]+)$') { $h[$k] = [string]$v } }
    elseif ($k -eq 'wallveil') { $h[$k] = [Math]::Min(90, [Math]::Max(0, [int]$v)) }
  }
  [IO.File]::WriteAllText((Join-Path $ROOT 'settings.json'), (ConvertTo-Json -InputObject $h -Depth 3 -Compress), (New-Object Text.UTF8Encoding($false)))
}

# ---------- Fond d'ecran importe : %APPDATA%\.moonlight\wallpaper\wall.(png|jpg|webp|gif) ----------
function Get-WallpaperFile {
  $d = Join-Path $ROOT 'wallpaper'
  if (-not (Test-Path $d)) { return $null }
  $f = Get-ChildItem $d -Filter 'wall.*' -File -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($f) { $f.FullName } else { $null }
}
function Save-Wallpaper($name, $stream) {
  $ext = [IO.Path]::GetExtension([string]$name).ToLower()
  if ($ext -eq '.jpeg') { $ext = '.jpg' }
  if ($ext -notin @('.png', '.jpg', '.webp', '.gif')) { throw 'Format non pris en charge. Utilise une image PNG, JPG, WEBP ou GIF.' }
  $d = Join-Path $ROOT 'wallpaper'; New-Item -ItemType Directory $d -Force | Out-Null
  $part = Join-Path $d 'incoming.part'
  $fs = [IO.File]::Create($part); $tot = 0
  try {
    $buf = New-Object byte[] 81920
    while (($n = $stream.Read($buf, 0, $buf.Length)) -gt 0) {
      $tot += $n; if ($tot -gt 20MB) { throw "Image trop lourde (20 Mo maximum)." }
      $fs.Write($buf, 0, $n)
    }
  } catch { $fs.Dispose(); Remove-Item $part -Force -ErrorAction SilentlyContinue; throw } 
  $fs.Dispose()
  # on verifie que c'est vraiment une image (et pas un autre fichier renomme)
  $b = [IO.File]::ReadAllBytes($part); $ok = $false
  if ($b.Length -gt 12) {
    if ($b[0] -eq 0x89 -and $b[1] -eq 0x50 -and $b[2] -eq 0x4E -and $b[3] -eq 0x47) { $ok = ($ext -eq '.png') }
    elseif ($b[0] -eq 0xFF -and $b[1] -eq 0xD8) { $ok = ($ext -eq '.jpg') }
    elseif ($b[0] -eq 0x47 -and $b[1] -eq 0x49 -and $b[2] -eq 0x46) { $ok = ($ext -eq '.gif') }
    elseif ($b[0] -eq 0x52 -and $b[1] -eq 0x49 -and $b[2] -eq 0x46 -and $b[3] -eq 0x46 -and $b[8] -eq 0x57) { $ok = ($ext -eq '.webp') }
  }
  if (-not $ok) { Remove-Item $part -Force -ErrorAction SilentlyContinue; throw "Ce fichier n'est pas une image valide." }
  Get-ChildItem $d -Filter 'wall.*' -File | Remove-Item -Force -ErrorAction SilentlyContinue
  Move-Item -LiteralPath $part -Destination (Join-Path $d ('wall' + $ext)) -Force
  Save-Settings ([pscustomobject]@{ wallpaper = 'file' })
  [DateTime]::UtcNow.Ticks
}
function Remove-Wallpaper {
  $d = Join-Path $ROOT 'wallpaper'
  if (Test-Path $d) { Get-ChildItem $d -File | Remove-Item -Force -ErrorAction SilentlyContinue }
  Save-Settings ([pscustomobject]@{ wallpaper = 'none' })
}
