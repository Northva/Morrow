# =============================================================
# Packs
# Recherche et installation de modpacks / packs de ressources
# =============================================================

# ---------- Recherche et installation de packs ----------
# Clé : variable d'environnement, puis celle de l'utilisateur (Réglages), puis celle fournie avec le launcher (app/curseforge.key)
function Get-CfKey {
  if ($env:CURSEFORGE_API_KEY) { return $env:CURSEFORGE_API_KEY }
  foreach ($f in @((Join-Path $ROOT 'curseforge.key'), (Join-Path (Split-Path $WEB) 'curseforge.key'))) {
    if (Test-Path $f) { $k = (Get-Content $f -Raw).Trim(); if ($k) { return $k } }
  }
  ''
}
function Search-Packs($o) {
  $type = [string]$o.type
  if ($o.provider -eq 'modrinth') {
    $fac = New-Object Collections.ArrayList; [void]$fac.Add("project_type:$type")
    foreach ($c in @($o.category, $o.resolution, $o.loader)) { if ($c) { [void]$fac.Add("categories:$c") } }
    if ($o.version) { [void]$fac.Add("versions:$($o.version)") }
    $facets = '[' + ((@($fac) | ForEach-Object { '["' + $_ + '"]' }) -join ',') + ']'
    $q = [Uri]::EscapeDataString([string]$o.query)
    $j = Get-Json ("https://api.modrinth.com/v2/search?limit=24&query=$q&facets=" + [Uri]::EscapeDataString($facets))
    return @($j.hits | ForEach-Object { @{ id = $_.project_id; title = $_.title; author = $_.author; desc = $_.description; icon = $_.icon_url; downloads = $_.downloads } })
  }
  $key = Get-CfKey; if (-not $key) { throw 'Clé API CurseForge manquante (voir Réglages).' }
  $cls = if ($type -eq 'modpack') { 4471 } elseif ($type -eq 'mod') { 6 } else { 12 }
  $text = (@($o.query, $o.category, $o.resolution) | Where-Object { $_ }) -join ' '
  $cfLoader = @{ forge = 1; fabric = 4; quilt = 5; neoforge = 6 }[[string]$o.loader]
  $u = "https://api.curseforge.com/v1/mods/search?gameId=432&classId=$cls&pageSize=24&sortField=2&sortOrder=desc"
  if ($text) { $u += '&searchFilter=' + [Uri]::EscapeDataString($text) }
  if ($o.version) { $u += '&gameVersion=' + $o.version }
  if ($type -eq 'mod' -and $cfLoader) { $u += "&modLoaderType=$cfLoader" }
  $j = Get-Json $u @{ 'x-api-key' = $key }
  @($j.data | ForEach-Object { @{ id = $_.id; title = $_.name; author = @($_.authors)[0].name; desc = $_.summary; icon = $_.logo.thumbnailUrl; downloads = $_.downloadCount } })
}
function Install-Modpack($id, $title) {
  $vs = @(Get-JsonList "https://api.modrinth.com/v2/project/$id/version"); $file = $null
  foreach ($v in $vs) { foreach ($f in @($v.files)) { if (-not $file -and $f.filename -like '*.mrpack') { $file = $f } } }
  if (-not $file) { throw 'Aucun fichier .mrpack trouvé.' }
  $tmp = Join-Path $ROOT 'tmp.mrpack'; Log "Téléchargement du modpack $title…"; Get-File $file.url $tmp
  $zip = [IO.Compression.ZipFile]::OpenRead($tmp)
  try {
    $sr = New-Object IO.StreamReader($zip.GetEntry('modrinth.index.json').Open()); $index = $sr.ReadToEnd() | ConvertFrom-Json; $sr.Close()
    $d = $index.dependencies
    $loader = if ($d.'fabric-loader') { 'fabric' } elseif ($d.'quilt-loader') { 'quilt' } elseif ($d.neoforge) { 'neoforge' } elseif ($d.forge) { 'forge' } else { 'vanilla' }
    $inst = Add-Inst $title $d.minecraft $loader 'release'
    $dir = [IO.Path]::GetFullPath((Join-Path $ROOT "instances\$($inst.id)"))
    $items = New-Object Collections.ArrayList
    foreach ($f in @($index.files)) {
      if ($f.env -and $f.env.client -eq 'unsupported') { continue }
      $dst = [IO.Path]::GetFullPath((Join-Path $dir ($f.path.Replace('/', '\'))))
      if ($dst.StartsWith($dir)) { [void]$items.Add(@{ url = @($f.downloads)[0]; path = $dst }) }
    }
    Get-Many $items 'mods'
    foreach ($en in $zip.Entries) {
      if ($en.Name -and $en.FullName -match '^(?:client-)?overrides/(.+)') {
        $dst = [IO.Path]::GetFullPath((Join-Path $dir $Matches[1].Replace('/', '\')))
        if (-not $dst.StartsWith($dir)) { continue }
        New-Item -ItemType Directory (Split-Path $dst) -Force | Out-Null
        [IO.Compression.ZipFileExtensions]::ExtractToFile($en, $dst, $true)
      }
    }
  } finally { $zip.Dispose(); Remove-Item $tmp -Force -ErrorAction SilentlyContinue }
  $inst
}
function Install-Item($o) {
  if ($o.type -eq 'modpack') {
    if ($o.provider -ne 'modrinth') { throw "Les modpacks CurseForge ne sont pas gérés : utilise Modrinth." }
    return @{ instance = (Install-Modpack $o.id $o.title) }
  }
  if ($o.instanceId -and $o.instanceId -notmatch '^[0-9a-f]+$') { throw 'Instance invalide.' }
  $base = if ($o.instanceId) { Join-Path $ROOT "instances\$($o.instanceId)" } else { Join-Path $ROOT 'game' }
  if ($o.provider -eq 'modrinth') {
    $qp = @(); if ($o.version) { $qp += 'game_versions=' + [Uri]::EscapeDataString('["' + $o.version + '"]') }
    if ($o.type -eq 'mod' -and $o.loader) { $qp += 'loaders=' + [Uri]::EscapeDataString('["' + $o.loader + '"]') }
    $q = if ($qp.Count) { '?' + ($qp -join '&') } else { '' }
    $vs = @(Get-JsonList "https://api.modrinth.com/v2/project/$($o.id)/version$q")
    if ($vs.Count -eq 0) { throw 'Aucune version compatible.' }
    $f = @($vs[0].files | Where-Object { $_.primary })[0]; if (-not $f) { $f = @($vs[0].files)[0] }
    $url = $f.url; $name = $f.filename
  } else {
    $key = Get-CfKey; if (-not $key) { throw 'Clé API CurseForge manquante (voir Réglages).' }
    $qp = @(); if ($o.version) { $qp += "gameVersion=$($o.version)" }
    $cl = @{ forge = 1; fabric = 4; quilt = 5; neoforge = 6 }[[string]$o.loader]
    if ($o.type -eq 'mod' -and $cl) { $qp += "modLoaderType=$cl" }
    $q = if ($qp.Count) { '?' + ($qp -join '&') } else { '' }
    $j = Get-Json "https://api.curseforge.com/v1/mods/$($o.id)/files$q" @{ 'x-api-key' = $key }
    $fl = @($j.data); if ($fl.Count -eq 0) { throw 'Aucune version compatible.' }
    $url = $fl[0].downloadUrl; $name = $fl[0].fileName
    if (-not $url) { throw "Cet auteur interdit le téléchargement hors CurseForge." }
  }
  $name = [IO.Path]::GetFileName([string]$name)
  $sub = if ($o.type -eq 'mod') { 'mods' } else { 'resourcepacks' }
  Get-File $url (Join-Path $base "$sub\$name")
  @{ file = $name }
}
