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
    elseif ($k -eq 'wallpaper') { if (([string]$v) -match '^(none|file|preset:[a-z0-9-]+|lib:[0-9a-f]{10})$') { $h[$k] = [string]$v } }
    elseif ($k -eq 'wallveil') { $h[$k] = [Math]::Min(90, [Math]::Max(0, [int]$v)) }
  }
  [IO.File]::WriteAllText((Join-Path $ROOT 'settings.json'), (ConvertTo-Json -InputObject $h -Depth 3 -Compress), (New-Object Text.UTF8Encoding($false)))
}

# ---------- Bibliotheque de fonds d'ecran : %APPDATA%\.moonlight\wallpaper\<id>.(png|jpg|webp|gif) + library.json ----------
function Get-WallDir { $d = Join-Path $ROOT 'wallpaper'; New-Item -ItemType Directory $d -Force | Out-Null; $d }
function Read-WallLib {
  $d = Get-WallDir; $f = Join-Path $d 'library.json'; $l = @()
  if (Test-Path -LiteralPath $f) {
    try {
      $j = [IO.File]::ReadAllText($f, [Text.Encoding]::UTF8) | ConvertFrom-Json
      foreach ($x in @($j)) { if ($x -and ([string]$x.id) -match '^[0-9a-f]{10}$') { $l += [pscustomobject]@{ id = [string]$x.id; name = [string]$x.name; ext = [string]$x.ext } } }
    } catch {}
  }
  # on ne garde que les images qui existent encore sur le disque
  @($l | Where-Object { [IO.File]::Exists((Join-Path $d ($_.id + $_.ext))) })
}
function Write-WallLib($l) {
  $parts = @(@($l) | Where-Object { $_ } | ForEach-Object { ConvertTo-Json -InputObject $_ -Compress })
  [IO.File]::WriteAllText((Join-Path (Get-WallDir) 'library.json'), ('[' + ($parts -join ',') + ']'), (New-Object Text.UTF8Encoding($false)))
}
# Liste des images de la bibliotheque (et range l'ancien fond unique wall.* dans la bibliotheque)
function Get-WallpaperList {
  $d = Get-WallDir
  $old = Get-ChildItem -LiteralPath $d -Filter 'wall.*' -File -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($old) {
    try {
      $id = [guid]::NewGuid().ToString('N').Substring(0, 10); $ext = $old.Extension.ToLower()
      Move-Item -LiteralPath $old.FullName -Destination (Join-Path $d ($id + $ext)) -Force
      Write-WallLib (@(Read-WallLib) + [pscustomobject]@{ id = $id; name = 'Mon image'; ext = $ext })
      if ([string](Read-Settings)['wallpaper'] -eq 'file') { Save-Settings ([pscustomobject]@{ wallpaper = "lib:$id" }) }
    } catch {}
  }
  foreach ($x in @(Read-WallLib)) { @{ id = $x.id; name = $x.name } }
}
function Get-WallpaperFile($id) {
  if ([string]$id -notmatch '^[0-9a-f]{10}$') { return $null }
  $e = @(Read-WallLib) | Where-Object { $_.id -eq $id } | Select-Object -First 1
  if ($e) { return (Join-Path (Get-WallDir) ($e.id + $e.ext)) }
  $null
}
function Save-Wallpaper($name, $stream) {
  $ext = [IO.Path]::GetExtension([string]$name).ToLower()
  if ($ext -eq '.jpeg') { $ext = '.jpg' }
  if ($ext -notin @('.png', '.jpg', '.webp', '.gif')) { throw 'Format non pris en charge. Utilise une image PNG, JPG, WEBP ou GIF.' }
  $lib = @(Read-WallLib)
  if ($lib.Count -ge 40) { throw 'La bibliothèque est pleine (40 images) : supprime-en une avant d''en importer une autre.' }
  $d = Get-WallDir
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
  $id = [guid]::NewGuid().ToString('N').Substring(0, 10)
  Move-Item -LiteralPath $part -Destination (Join-Path $d ($id + $ext)) -Force
  $label = ([IO.Path]::GetFileNameWithoutExtension([string]$name)) -replace '[\x00-\x1F]', ''
  if (-not $label.Trim()) { $label = 'Image' }; if ($label.Length -gt 40) { $label = $label.Substring(0, 40) }
  Write-WallLib ($lib + [pscustomobject]@{ id = $id; name = $label; ext = $ext })
  Save-Settings ([pscustomobject]@{ wallpaper = "lib:$id" })
  @{ id = $id; name = $label; v = [string][DateTime]::UtcNow.Ticks }
}
# Sans id : "aucun fond" (la bibliotheque est conservee). Avec id : supprime cette image de la bibliotheque.
function Remove-Wallpaper($id) {
  if ($id) {
    if ([string]$id -notmatch '^[0-9a-f]{10}$') { throw 'Image invalide.' }
    $lib = @(Read-WallLib)
    $e = $lib | Where-Object { $_.id -eq $id } | Select-Object -First 1
    if ($e) { Remove-Item -LiteralPath (Join-Path (Get-WallDir) ($e.id + $e.ext)) -Force -ErrorAction SilentlyContinue }
    Write-WallLib @($lib | Where-Object { $_.id -ne $id })
    if ([string](Read-Settings)['wallpaper'] -eq "lib:$id") { Save-Settings ([pscustomobject]@{ wallpaper = 'none' }) }
  } else {
    Save-Settings ([pscustomobject]@{ wallpaper = 'none' })
  }
}
