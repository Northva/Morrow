# =============================================================
# Libraries
# Règles, bibliothèques, natives et assets du jeu
# =============================================================

# ---------- Regles, bibliotheques, assets ----------
function Test-Rules($rules) {
  if (-not $rules) { return $true }
  $ok = $false
  foreach ($r in @($rules)) {
    $ap = $true
    if ($r.os) {
      if ($r.os.name -and $r.os.name -ne 'windows') { $ap = $false }
      if ($r.os.arch -and $r.os.arch -ne 'x64' -and $r.os.arch -ne 'amd64') { $ap = $false }
      if ($r.os.version -and ([Environment]::OSVersion.Version.ToString() -notmatch $r.os.version)) { $ap = $false }
    }
    if ($r.features) { $ap = $false }
    if ($ap) { $ok = ($r.action -eq 'allow') }
  }
  $ok
}
function Lib-Artifact($lib) {
  if ($lib.downloads) {
    if ($lib.downloads.artifact) { $a = $lib.downloads.artifact; return @{ path = $a.path; url = $a.url; size = $a.size } }
    return $null
  }
  if ($lib.name) {
    $p = ([string]$lib.name).Split(':'); $g = $p[0].Replace('.', '/'); $cl = ''
    if ($p.Count -gt 3) { $cl = '-' + $p[3] }
    $rel = "$g/$($p[1])/$($p[2])/$($p[1])-$($p[2])$cl.jar"
    $base = if ($lib.url) { [string]$lib.url } else { 'https://libraries.minecraft.net/' }
    if (-not $base.EndsWith('/')) { $base += '/' }
    return @{ path = $rel; url = ($base + $rel); size = 0 }
  }
  $null
}
function Prepare-Libs($meta, $jar) {
  $libroot = Join-Path $ROOT 'mc\libraries'
  $cp = New-Object Collections.ArrayList; $dl = New-Object Collections.ArrayList
  $nat = New-Object Collections.ArrayList; $seen = @{}
  foreach ($lib in @($meta.libraries)) {
    if (-not (Test-Rules $lib.rules)) { continue }
    $pp = ([string]$lib.name).Split(':'); $key = $pp[0] + ':' + $pp[1]
    if ($pp.Count -gt 3) { $key += ':' + $pp[3] }
    if ($seen.ContainsKey($key)) { continue }; $seen[$key] = $true
    $a = Lib-Artifact $lib
    if ($a) {
      $full = Join-Path $libroot ($a.path.Replace('/', '\'))
      if ($a.url -and (Need-File $full $a.size)) { [void]$dl.Add(@{ url = $a.url; path = $full }) }
      [void]$cp.Add($full)
    }
    if ($lib.natives -and $lib.natives.windows) {
      $cl = ([string]$lib.natives.windows).Replace('${arch}', '64')
      $c = $lib.downloads.classifiers.$cl
      if ($c) {
        $nf = Join-Path $libroot ($c.path.Replace('/', '\'))
        if (Need-File $nf $c.size) { [void]$dl.Add(@{ url = $c.url; path = $nf }) }
        [void]$nat.Add($nf)
      }
    }
  }
  [void]$cp.Add($jar)
  @{ cp = $cp; dl = $dl; nat = $nat }
}
function Expand-Natives($files, $dest) {
  foreach ($f in $files) {
    $z = [IO.Compression.ZipFile]::OpenRead($f)
    try {
      foreach ($e in $z.Entries) {
        if (-not $e.Name -or $e.FullName -like 'META-INF/*') { continue }
        [IO.Compression.ZipFileExtensions]::ExtractToFile($e, (Join-Path $dest $e.Name), $true)
      }
    } finally { $z.Dispose() }
  }
}
function Prepare-Assets($meta, $gameDir) {
  $ai = $meta.assetIndex; $aroot = Join-Path $ROOT 'mc\assets'
  $idxPath = Join-Path $aroot "indexes\$($ai.id).json"
  if (-not (Test-Path $idxPath)) { Get-File $ai.url $idxPath }
  $idx = Get-Content $idxPath -Raw -Encoding UTF8 | ConvertFrom-Json
  # Verification complete des milliers de fichiers : faite une fois, puis seulement tous les 14 jours (marqueur .verified)
  $mark = Join-Path $aroot "indexes\$($ai.id).verified"
  $fresh = $false
  try { if ([IO.File]::Exists($mark) -and (((Get-Date) - [IO.File]::GetLastWriteTime($mark)).TotalDays -lt 14)) { $fresh = $true } } catch {}
  $objRoot = Join-Path $aroot 'objects'
  $gameAssets = $aroot
  if ($idx.virtual -or $idx.map_to_resources) { $gameAssets = if ($idx.map_to_resources) { Join-Path $gameDir 'resources' } else { Join-Path $aroot 'virtual\legacy' } }
  if (-not $fresh) {
    $items = New-Object Collections.ArrayList
    foreach ($p in $idx.objects.PSObject.Properties) {
      $h = [string]$p.Value.hash; $pre = $h.Substring(0, 2)
      $path = $objRoot + '\' + $pre + '\' + $h
      $fi = New-Object IO.FileInfo $path
      if (-not $fi.Exists -or ($p.Value.size -and $fi.Length -ne [int64]$p.Value.size)) { [void]$items.Add(@{ url = "https://resources.download.minecraft.net/$pre/$h"; path = $path }) }
    }
    Get-Many $items 'assets'
    try { [IO.File]::WriteAllText($mark, (Get-Date).ToString('s')) } catch {}
  }
  if ($gameAssets -ne $aroot) {
    foreach ($p in $idx.objects.PSObject.Properties) {
      $h = [string]$p.Value.hash
      $src = $objRoot + '\' + $h.Substring(0, 2) + '\' + $h
      $dst = Join-Path $gameAssets ($p.Name.Replace('/', '\'))
      if (-not [IO.File]::Exists($dst)) { New-Item -ItemType Directory (Split-Path $dst) -Force | Out-Null; Copy-Item $src $dst }
    }
  }
  @{ root = $aroot; game = $gameAssets }
}
