# =============================================================
# Versions
# Liste des versions Minecraft et fichiers de version (JSON)
# =============================================================

# ---------- Versions ----------
function Get-Manifest {
  if ($S.manifest) { return $S.manifest }
  $cache = Join-Path $ROOT 'manifest-cache.json'
  try {
    $j = Get-Json 'https://launchermeta.mojang.com/mc/game/version_manifest_v2.json'
    ConvertTo-Json -InputObject @($j.versions) -Depth 4 -Compress | Set-Content $cache -Encoding UTF8
    $S.manifest = @($j.versions)
  } catch {
    if (Test-Path $cache) { $S.manifest = @(Get-Content $cache -Raw -Encoding UTF8 | ConvertFrom-Json) } else { throw }
  }
  $S.manifest
}

# ---------- Fichiers de version ----------
function Merge-Meta($p, $c) {
  $m = $p
  Set-Prop $m 'id' $c.id
  if ($c.mainClass) { Set-Prop $m 'mainClass' $c.mainClass }
  Set-Prop $m 'libraries' @(Nn (@($c.libraries) + @($p.libraries)))
  if ($c.arguments) {
    $pj = @(); $pg = @()
    if ($p.arguments) { $pj = Nn $p.arguments.jvm; $pg = Nn $p.arguments.game }
    elseif ($p.minecraftArguments) { $pg = @(([string]$p.minecraftArguments) -split ' '); $pj = @('-Djava.library.path=${natives_directory}', '-cp', '${classpath}') }
    Set-Prop $m 'arguments' ([pscustomobject]@{ jvm = @($pj + (Nn $c.arguments.jvm)); game = @($pg + (Nn $c.arguments.game)) })
  }
  if ($c.minecraftArguments) { Set-Prop $m 'minecraftArguments' $c.minecraftArguments }
  $m
}
function Get-VersionMeta($id) {
  $vf = Join-Path $ROOT "mc\versions\$id\$id.json"
  if (-not (Test-Path $vf)) {
    $e = Get-Manifest | Where-Object { $_.id -eq $id } | Select-Object -First 1
    if (-not $e) { throw "Version inconnue : $id" }
    New-Item -ItemType Directory (Split-Path $vf) -Force | Out-Null
    Set-Content $vf (Get-Text $e.url) -Encoding UTF8
  }
  $m = Get-Content $vf -Raw -Encoding UTF8 | ConvertFrom-Json
  if ($m.inheritsFrom) { $m = Merge-Meta (Get-VersionMeta $m.inheritsFrom) $m }
  else { Set-Prop $m 'jarId' $m.id }
  $m
}
