# =============================================================
# Loaders
# Fabric, Forge et NeoForge
# =============================================================

# ---------- Loaders ----------
function Prepare-Fabric($mc) {
  $loaders = @(Get-JsonList "https://meta.fabricmc.net/v2/versions/loader/$mc")
  if ($loaders.Count -eq 0) { throw "Fabric n'existe pas pour $mc." }
  $first = $loaders[0]; if ($first -is [array]) { $first = $first[0] }
  $lv = @($first.loader.version)[0]
  if (-not $lv -or "$lv" -match '\s') { throw "Version du loader Fabric illisible pour $mc." }
  $lv = "$lv"; $id = "fabric-loader-$lv-$mc"
  $f = Join-Path $ROOT "mc\versions\$id\$id.json"
  if (-not (Test-Path $f)) { Get-File "https://meta.fabricmc.net/v2/versions/loader/$mc/$lv/profile/json" $f }
  $id
}
function Run-Installer($url, $id, $java) {
  $shared = Join-Path $ROOT 'mc'; $jsonPath = Join-Path $shared "versions\$id\$id.json"
  if (Test-Path $jsonPath) { return $id }
  New-Item -ItemType Directory $shared -Force | Out-Null
  $jar = Join-Path $shared 'installer.jar'
  Log "Téléchargement de l'installateur du loader…"; Get-File $url $jar
  $lp = Join-Path $shared 'launcher_profiles.json'
  if (-not (Test-Path $lp)) { Set-Content $lp '{"profiles":{}}' }
  Log 'Installation du loader (cela peut prendre une minute)…'
  $p = Start-Process $java -ArgumentList '-jar', "`"$jar`"", '--installClient', "`"$shared`"" -WorkingDirectory $shared -WindowStyle Hidden -Wait -PassThru
  Remove-Item $jar -Force -ErrorAction SilentlyContinue
  if ($p.ExitCode -ne 0 -or -not (Test-Path $jsonPath)) { throw "L'installation du loader a échoué." }
  $id
}
function Prepare-Forge($mc, $java) {
  $j = Get-Json 'https://files.minecraftforge.net/net/minecraftforge/forge/promotions_slim.json'
  $fv = $j.promos."$mc-recommended"; if (-not $fv) { $fv = $j.promos."$mc-latest" }
  if (-not $fv) { throw "Forge n'existe pas pour $mc." }
  Run-Installer "https://maven.minecraftforge.net/net/minecraftforge/forge/$mc-$fv/forge-$mc-$fv-installer.jar" "$mc-forge-$fv" $java
}
function Prepare-NeoForge($mc, $java) {
  $pt = $mc.Split('.'); $minor = $pt[1]; $patch = if ($pt.Count -gt 2) { $pt[2] } else { '0' }
  $j = Get-Json 'https://maven.neoforged.net/api/maven/versions/releases/net/neoforged/neoforge'
  $list = @($j.versions | Where-Object { $_.StartsWith("$minor.$patch.") -and $_ -notmatch 'beta' })
  if ($list.Count -eq 0) { throw "NeoForge n'existe pas pour $mc." }
  $v = $list[$list.Count - 1]
  Run-Installer "https://maven.neoforged.net/releases/net/neoforged/neoforge/$v/neoforge-$v-installer.jar" "neoforge-$v" $java
}
