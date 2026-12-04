# =============================================================
# Launch
# Construction de la commande et démarrage de Minecraft
# =============================================================

# ---------- Lancement ----------
function Expand-Str($s, $vars) {
  [regex]::Replace([string]$s, '\$\{(\w+)\}', [Text.RegularExpressions.MatchEvaluator] { param($m) $k = $m.Groups[1].Value; if ($vars.ContainsKey($k)) { [string]$vars[$k] } else { '' } })
}
function Build-Args($list, $vars) {
  $o = New-Object Collections.ArrayList
  foreach ($a in @($list)) {
    if ($null -eq $a) { continue }
    if ($a -is [string]) { [void]$o.Add((Expand-Str $a $vars)) }
    elseif (Test-Rules $a.rules) { foreach ($v in @($a.value)) { [void]$o.Add((Expand-Str $v $vars)) } }
  }
  return , @($o.ToArray())
}
function Q-Arg($a) {
  if ($a -eq '') { return '""' }
  if ($a -match '[\s"]') { $s = $a -replace '(\\*)"', '$1$1\"'; $s = $s -replace '(\\+)$', '$1$1'; return '"' + $s + '"' }
  $a
}
# Cherche la cause d'un plantage : rapport de crash recent, sinon les dernieres erreurs de logs\latest.log
function Get-CrashHint($gameDir, $since) {
  try {
    $cr = Join-Path $gameDir 'crash-reports'
    if (Test-Path -LiteralPath $cr) {
      $f = Get-ChildItem -LiteralPath $cr -Filter '*.txt' -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -ge $since } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
      if ($f) {
        $ls = @([IO.File]::ReadAllLines($f.FullName) | Select-Object -First 30)
        $d = @($ls | Where-Object { $_ -match '^Description:' })[0]
        $ex = @($ls | Where-Object { $_ -match 'Exception|Error' })[0]
        return " Rapport : $($f.FullName) — $d $ex".Trim()
      }
    }
    $lg = Join-Path $gameDir 'logs\latest.log'
    if ((Test-Path -LiteralPath $lg) -and ((Get-Item -LiteralPath $lg).LastWriteTime -ge $since)) {
      $fs = New-Object IO.FileStream($lg, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
      try { $sr = New-Object IO.StreamReader($fs); $all = $sr.ReadToEnd() } finally { $fs.Dispose() }
      $errs = @($all -split "`n" | Where-Object { $_ -match 'Exception|Caused by|FATAL|requires|incompatible|Incompatible|Mixin apply failed' } | Select-Object -Last 3)
      if ($errs.Count) { return " Journal : $lg — " + (($errs | ForEach-Object { $_.Trim() }) -join ' | ') }
      return " Journal : $lg"
    }
  } catch {}
  ''
}
function Start-Game($o) {
  $ram = if ($o.ram) { [int]$o.ram } else { 4 }
  $mc = [string]$o.version; $loader = 'vanilla'; $gameDir = Join-Path $ROOT 'game'
  if ($o.instanceId) {
    if ($o.instanceId -notmatch '^[0-9a-f]+$') { throw 'Instance invalide.' }
    $inst = @(Read-Inst) | Where-Object { $_.id -eq $o.instanceId } | Select-Object -First 1
    if (-not $inst) { throw 'Instance introuvable.' }
    $mc = $inst.version; $loader = $inst.loader; $gameDir = Join-Path $ROOT "instances\$($inst.id)"
  }
  if (-not $mc) { throw 'Choisis une version.' }
  New-Item -ItemType Directory $gameDir -Force | Out-Null

  $vanilla = Get-VersionMeta $mc
  $major = if ($vanilla.javaVersion) { [int]$vanilla.javaVersion.majorVersion } else { 8 }
  $javaw = Ensure-Java $major; $java = $javaw -replace 'javaw\.exe$', 'java.exe'

  $verId = $mc
  if ($loader -eq 'fabric') { $verId = Prepare-Fabric $mc }
  elseif ($loader -eq 'forge') { $verId = Prepare-Forge $mc $java }
  elseif ($loader -eq 'neoforge') { $verId = Prepare-NeoForge $mc $java }
  elseif ($loader -ne 'vanilla') { throw "Le loader $loader n'est pas encore géré." }
  $meta = Get-VersionMeta $verId

  Log 'Préparation des fichiers…'
  $jarId = $meta.jarId; $jar = Join-Path $ROOT "mc\versions\$jarId\$jarId.jar"
  $cj = $meta.downloads.client
  if ($cj -and (Need-File $jar $cj.size)) { Log 'Téléchargement du jeu…'; Get-File $cj.url $jar }
  $natDir = Join-Path $ROOT "mc\natives\$verId"
  if (Test-Path $natDir) { Remove-Item $natDir -Recurse -Force -ErrorAction SilentlyContinue }
  New-Item -ItemType Directory $natDir -Force | Out-Null
  $L = Prepare-Libs $meta $jar
  Get-Many $L.dl 'bibliothèques'
  Expand-Natives $L.nat $natDir
  $A = Prepare-Assets $meta $gameDir

  Ensure-Login
  $acc = $S.account
  $vars = @{
    auth_player_name = $acc.name; version_name = $verId; game_directory = $gameDir
    assets_root = $A.root; game_assets = $A.game; assets_index_name = $meta.assetIndex.id
    auth_uuid = $acc.uuid; auth_access_token = $acc.token; user_type = $acc.type; version_type = $meta.type
    clientid = ''; auth_xuid = ''; user_properties = '{}'; natives_directory = $natDir
    launcher_name = 'Moonlight'; launcher_version = '0.3'; classpath = ($L.cp -join ';'); classpath_separator = ';'
    library_directory = (Join-Path $ROOT 'mc\libraries'); primary_jar = $jar
  }
  if ($meta.arguments) {
    $jvm = Build-Args $meta.arguments.jvm $vars
    $game = Build-Args $meta.arguments.game $vars
  } else {
    $jvm = @("-Djava.library.path=$natDir", '-cp', $vars.classpath)
    $game = @(([string]$meta.minecraftArguments) -split ' ' | ForEach-Object { Expand-Str $_ $vars })
  }
  $all = @("-Xmx${ram}G", '-Xms1G') + @($jvm) + @([string]$meta.mainClass) + @($game)
  $psi = New-Object Diagnostics.ProcessStartInfo
  $psi.FileName = $javaw; $psi.Arguments = (($all | ForEach-Object { Q-Arg $_ }) -join ' ')
  $psi.WorkingDirectory = $gameDir; $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
  $cmdTxt = $psi.FileName + ' ' + $psi.Arguments
  if ($acc.token.Length -gt 8) { $cmdTxt = $cmdTxt.Replace($acc.token, '***') }
  Set-Content (Join-Path $ROOT 'derniere-commande.txt') $cmdTxt -Encoding UTF8
  Log 'Lancement de Minecraft…'
  $t0 = (Get-Date).AddSeconds(-3)
  $proc = [Diagnostics.Process]::Start($psi)
  if ($proc.WaitForExit(7000)) { throw ("Minecraft s'est arrêté tout de suite (code $($proc.ExitCode))." + (Get-CrashHint $gameDir $t0)) }
}
