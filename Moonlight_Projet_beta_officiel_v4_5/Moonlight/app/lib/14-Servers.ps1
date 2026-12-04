# =============================================================
# Serveurs
# Serveurs Minecraft gratuits sur ton PC : creation, demarrage, console, fichiers, logs, mods
# Dossier d'un serveur : %APPDATA%\.moonlight\servers\<id>   (liste : servers.json)
# =============================================================

# ---------- Liste ----------
function Read-Servers {
  $f = Join-Path $ROOT 'servers.json'
  if (-not (Test-Path $f)) { return @() }
  try { $j = [IO.File]::ReadAllText($f, [Text.Encoding]::UTF8) | ConvertFrom-Json } catch { return @() }
  if ($null -eq $j) { return @() }
  return @($j | Where-Object { $_ -and $_.id })
}
function Write-Servers($l) {
  $parts = @(@($l) | Where-Object { $_ } | ForEach-Object { ConvertTo-Json -InputObject $_ -Depth 4 -Compress })
  $json = '[' + ($parts -join ',') + ']'
  [IO.File]::WriteAllText((Join-Path $ROOT 'servers.json'), $json, (New-Object Text.UTF8Encoding($false)))
}
function Get-ServerEntry($id) {
  if ([string]$id -notmatch '^[0-9a-f]{10}$') { throw 'Serveur invalide.' }
  $sv = @(Read-Servers) | Where-Object { $_.id -eq $id } | Select-Object -First 1
  if (-not $sv) { throw 'Serveur introuvable.' }
  $sv
}
function Get-ServerDir($id) {
  if ([string]$id -notmatch '^[0-9a-f]{10}$') { throw 'Serveur invalide.' }
  [IO.Path]::GetFullPath((Join-Path $ROOT "servers\$id"))
}
# Chemin a l'interieur du dossier du serveur (jamais en dehors)
function Resolve-ServerPath($id, $rel) {
  $base = Get-ServerDir $id
  if (-not (Test-Path -LiteralPath $base)) { throw 'Serveur introuvable.' }
  $r2 = ([string]$rel).Replace('/', '\').Trim('\')
  $full = [IO.Path]::GetFullPath((Join-Path $base $r2))
  if ($full -ne $base -and -not $full.StartsWith($base + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'Chemin refusé.' }
  $full
}
function Get-ServerList {
  foreach ($sv in @(Read-Servers)) {
    @{ id = [string]$sv.id; name = [string]$sv.name; type = [string]$sv.type; version = [string]$sv.version; ram = [int]$sv.ram; port = [int]$sv.port; pack = [string]$sv.pack; running = [bool](Get-ServerPid $sv.id) }
  }
}

# ---------- Telechargement du serveur ----------
function Get-PaperUrl($mc) {
  try {
    $j = Get-Json "https://fill.papermc.io/v3/projects/paper/versions/$mc/builds/latest"
    $d = $j.downloads.'server:default'
    if ($d -and $d.url) { return [string]$d.url }
  } catch {}
  try {
    $j = Get-Json "https://api.papermc.io/v2/projects/paper/versions/$mc/builds"
    $bl = @($j.builds)
    if ($bl.Count -gt 0) {
      $last = $bl[$bl.Count - 1]; $n = [string]$last.downloads.application.name
      if ($n) { return "https://api.papermc.io/v2/projects/paper/versions/$mc/builds/$($last.build)/downloads/$n" }
    }
  } catch {}
  throw "Paper n'est pas disponible pour Minecraft $mc. Choisis une autre version, ou le type Vanilla."
}
function Get-FabricServerUrl($mc, $loaderVer = '') {
  $lvName = [string]$loaderVer
  if (-not $lvName) {
    $lo = $null
    try { $lo = Get-Json "https://meta.fabricmc.net/v2/versions/loader/$mc" } catch {}
    $lv = $null
    foreach ($x in $lo) { if ($x.loader.stable) { $lv = $x; break } }
    if (-not $lv) { foreach ($x in $lo) { $lv = $x; break } }
    if (-not $lv) { throw "Fabric n'est pas disponible pour Minecraft $mc. Choisis une autre version." }
    $lvName = [string]$lv.loader.version
  }
  $ins = Get-Json 'https://meta.fabricmc.net/v2/versions/installer'
  $iv = $null
  foreach ($x in $ins) { if ($x.stable) { $iv = $x; break } }
  if (-not $iv) { foreach ($x in $ins) { $iv = $x; break } }
  if (-not $iv) { throw "Impossible de trouver l'installeur Fabric." }
  "https://meta.fabricmc.net/v2/versions/loader/$mc/$lvName/$($iv.version)/server/jar"
}

# ---------- Creation ----------
function New-Server($b) {
  $name = ([string]$b.name).Trim(); if (-not $name) { $name = 'Mon serveur' }
  $name = $name -replace '[\x00-\x1F]', ''; if ($name.Length -gt 40) { $name = $name.Substring(0, 40) }
  $type = [string]$b.type
  if ($type -notin @('vanilla', 'paper', 'fabric')) { throw 'Type de serveur inconnu.' }
  $mc = [string]$b.version
  if ($mc -notmatch '^[0-9A-Za-z._-]+$') { throw 'Choisis une version de Minecraft.' }
  if (-not [bool]$b.eula) { throw 'Tu dois accepter le CLUF de Minecraft (minecraft.net/eula) pour créer un serveur.' }
  $ram = 2; if ($b.ram) { $ram = [int]$b.ram }; $ram = [Math]::Min(32, [Math]::Max(1, $ram))
  $port = 25565; if ($b.port) { $port = [int]$b.port }
  if ($port -lt 1024 -or $port -gt 65535) { throw 'Le port doit être compris entre 1024 et 65535.' }
  foreach ($o in @(Read-Servers)) { if ([int]$o.port -eq $port) { throw "Le port $port est déjà utilisé par « $($o.name) »." } }
  $id = [guid]::NewGuid().ToString('N').Substring(0, 10)
  $dir = Get-ServerDir $id
  New-Item -ItemType Directory $dir -Force | Out-Null
  try {
    $vanilla = Get-VersionMeta $mc
    $major = if ($vanilla.javaVersion) { [int]$vanilla.javaVersion.majorVersion } else { 8 }
    $jar = Join-Path $dir 'server.jar'
    if ($type -eq 'vanilla') {
      $dl = $vanilla.downloads.server
      if (-not $dl -or -not $dl.url) { throw "Il n'existe pas de serveur officiel pour Minecraft $mc." }
      Log 'Téléchargement du serveur Minecraft…'; Get-File ([string]$dl.url) $jar
    } elseif ($type -eq 'paper') {
      $u = Get-PaperUrl $mc; Log 'Téléchargement de Paper…'; Get-File $u $jar
    } else {
      $u = Get-FabricServerUrl $mc; Log 'Téléchargement de Fabric…'; Get-File $u $jar
    }
    $null = Ensure-Java $major
    $enc = New-Object Text.UTF8Encoding($false)
    [IO.File]::WriteAllText((Join-Path $dir 'eula.txt'), "eula=true`r`n", $enc)
    $motd = ($name -replace '[^\x20-\x7E]', '') -replace '[=:#!\\]', ''
    [IO.File]::WriteAllText((Join-Path $dir 'server.properties'), "server-port=$port`r`nmotd=$motd`r`n", $enc)
    if ($type -eq 'fabric') { New-Item -ItemType Directory (Join-Path $dir 'mods') -Force | Out-Null }
    if ($type -eq 'paper') { New-Item -ItemType Directory (Join-Path $dir 'plugins') -Force | Out-Null }
    $sv = [pscustomobject]@{ id = $id; name = $name; type = $type; version = $mc; ram = $ram; port = $port; java = $major }
    Write-Servers (@(Read-Servers) + $sv)
    Log 'Serveur créé.'
    @{ id = $id; name = $name }
  } catch {
    Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
    throw
  }
}

# ---------- Creation depuis un modpack (Modrinth) ----------
# Telecharge le .mrpack, lit le Minecraft + loader demandes, installe le serveur Fabric correspondant,
# telecharge les mods (sauf ceux reserves au client) et copie les dossiers overrides / server-overrides.
function New-ServerFromModpack($b) {
  $pid0 = [string]$b.id
  if ($pid0 -notmatch '^[0-9A-Za-z]+$') { throw 'Modpack invalide.' }
  $title = (([string]$b.title).Trim()) -replace '[\x00-\x1F]', ''
  $name = (([string]$b.name).Trim()) -replace '[\x00-\x1F]', ''
  if (-not $name) { $name = $title }; if (-not $name) { $name = 'Mon serveur' }
  if ($name.Length -gt 40) { $name = $name.Substring(0, 40) }
  if (-not [bool]$b.eula) { throw 'Tu dois accepter le CLUF de Minecraft (minecraft.net/eula) pour créer un serveur.' }
  $ram = 4; if ($b.ram) { $ram = [int]$b.ram }; $ram = [Math]::Min(32, [Math]::Max(1, $ram))
  $port = 25565; if ($b.port) { $port = [int]$b.port }
  if ($port -lt 1024 -or $port -gt 65535) { throw 'Le port doit être compris entre 1024 et 65535.' }
  foreach ($o in @(Read-Servers)) { if ([int]$o.port -eq $port) { throw "Le port $port est déjà utilisé par « $($o.name) »." } }
  $id = [guid]::NewGuid().ToString('N').Substring(0, 10)
  $dir = Get-ServerDir $id
  New-Item -ItemType Directory $dir -Force | Out-Null
  $enc = New-Object Text.UTF8Encoding($false)
  try {
    # 1. le fichier .mrpack (version stable la plus recente, sinon la plus recente)
    $vs = @(Get-JsonList "https://api.modrinth.com/v2/project/$pid0/version"); $file = $null
    foreach ($kind in @('release', '')) {
      foreach ($v in $vs) {
        if ($kind -and [string]$v.version_type -ne $kind) { continue }
        foreach ($f in @($v.files)) { if (-not $file -and [string]$f.filename -like '*.mrpack') { $file = $f } }
      }
      if ($file) { break }
    }
    if (-not $file) { throw 'Aucun fichier .mrpack trouvé pour ce modpack.' }
    $tmp = Join-Path $dir 'modpack.mrpack'
    Log "Téléchargement du modpack $title…"; Get-File ([string]$file.url) $tmp
    $zip = [IO.Compression.ZipFile]::OpenRead($tmp)
    try {
      $ie = $zip.GetEntry('modrinth.index.json')
      if (-not $ie) { throw 'Ce modpack est invalide (modrinth.index.json manquant).' }
      $sr = New-Object IO.StreamReader($ie.Open()); $index = $sr.ReadToEnd() | ConvertFrom-Json; $sr.Close()
      $d = $index.dependencies
      $mc = [string]$d.minecraft
      if ($mc -notmatch '^[0-9A-Za-z._-]+$') { throw 'Ce modpack ne précise pas de version de Minecraft.' }
      if ($d.'quilt-loader') { throw "Ce modpack utilise Quilt : les serveurs Quilt ne sont pas encore gérés. Choisis un modpack Fabric." }
      if ($d.neoforge -or $d.forge) { throw "Ce modpack utilise Forge/NeoForge : ces serveurs ne sont pas encore gérés. Choisis un modpack Fabric." }
      if (-not $d.'fabric-loader') { throw "Ce modpack n'utilise pas Fabric : seuls les modpacks Fabric sont gérés pour l'instant." }
      $loaderVer = [string]$d.'fabric-loader'

      # 2. le serveur Fabric + Java
      $vanilla = Get-VersionMeta $mc
      $major = if ($vanilla.javaVersion) { [int]$vanilla.javaVersion.majorVersion } else { 8 }
      Log 'Téléchargement de Fabric…'
      Get-File (Get-FabricServerUrl $mc $loaderVer) (Join-Path $dir 'server.jar')
      $null = Ensure-Java $major

      # 3. les mods (ceux reserves au client sont ignores)
      $items = New-Object Collections.ArrayList
      foreach ($f in @($index.files)) {
        if ($f.env -and [string]$f.env.server -eq 'unsupported') { continue }
        $dst = [IO.Path]::GetFullPath((Join-Path $dir ([string]$f.path).Replace('/', '\')))
        $u = [string]@($f.downloads)[0]
        if ($u -and $dst.StartsWith($dir + '\', [StringComparison]::OrdinalIgnoreCase)) { [void]$items.Add(@{ url = $u; path = $dst }) }
      }
      Get-Many $items 'mods'

      # 4. fichiers fournis par le modpack (config, scripts...) : overrides puis server-overrides
      foreach ($pre in @('overrides', 'server-overrides')) {
        foreach ($en in $zip.Entries) {
          if (-not $en.Name) { continue }
          $m = [regex]::Match($en.FullName, ('^' + $pre + '/(.+)$'))
          if (-not $m.Success) { continue }
          $rel = $m.Groups[1].Value
          $dst = [IO.Path]::GetFullPath((Join-Path $dir $rel.Replace('/', '\')))
          if (-not $dst.StartsWith($dir + '\', [StringComparison]::OrdinalIgnoreCase)) { continue }
          if ($dst -eq (Join-Path $dir 'server.jar') -or $dst -eq (Join-Path $dir 'modpack.mrpack')) { continue }
          New-Item -ItemType Directory (Split-Path $dst) -Force | Out-Null
          [IO.Compression.ZipFileExtensions]::ExtractToFile($en, $dst, $true)
        }
      }
    } finally { $zip.Dispose() }
    Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue

    # 5. reglages Moonlight (apres les overrides, pour que le port choisi soit respecte)
    [IO.File]::WriteAllText((Join-Path $dir 'eula.txt'), "eula=true`r`n", $enc)
    $motd = ($name -replace '[^\x20-\x7E]', '') -replace '[=:#!\\]', ''
    $lines = New-Object Collections.ArrayList
    $pf = Join-Path $dir 'server.properties'
    if (Test-Path -LiteralPath $pf) { foreach ($l in [IO.File]::ReadAllLines($pf)) { [void]$lines.Add($l) } }
    Set-PropLine $lines 'server-port' ([string]$port)
    Set-PropLine $lines 'motd' $motd
    [IO.File]::WriteAllLines($pf, [string[]]$lines.ToArray(), $enc)
    New-Item -ItemType Directory (Join-Path $dir 'mods') -Force | Out-Null

    $sv = [pscustomobject]@{ id = $id; name = $name; type = 'fabric'; version = $mc; ram = $ram; port = $port; java = $major; pack = $title }
    Write-Servers (@(Read-Servers) + $sv)
    Log "Serveur créé à partir du modpack $title."
    @{ id = $id; name = $name }
  } catch {
    Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
    throw
  }
}

# ---------- Demarrage / arret / commandes ----------
# Le serveur tourne en tache de fond, independamment de Moonlight : on le retrouve grace a moonlight.state (PID + heure de demarrage)
# et on lui parle par RCON (protocole de commande a distance de Minecraft), pas par un tuyau lie au launcher.
function Stop-Tree($procId) { try { & taskkill.exe /PID $procId /T /F 2>&1 | Out-Null } catch {} }
function Get-ServerPid($id) {
  $f = Join-Path (Get-ServerDir $id) 'moonlight.state'
  if (-not (Test-Path -LiteralPath $f)) { return 0 }
  try { $j = [IO.File]::ReadAllText($f) | ConvertFrom-Json } catch { return 0 }
  $procId = [int]$j.pid
  if ($procId -le 0) { return 0 }
  $p = Get-Process -Id $procId -ErrorAction SilentlyContinue
  if (-not $p) { return 0 }
  if ($j.start) {
    try { if ([string]$p.StartTime.ToUniversalTime().Ticks -ne [string]$j.start) { return 0 } } catch { return 0 }
  }
  $procId
}
function Get-PropValue($lines, $key) {
  $v = ''; $pat = '^\s*' + [regex]::Escape($key) + '\s*=\s*(.*)$'
  foreach ($l in $lines) { if ($l -match $pat) { $v = $Matches[1].Trim() } }
  $v
}
function Set-PropLine($lines, $key, $val) {
  $pat = '^\s*' + [regex]::Escape($key) + '\s*='
  for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match $pat) { $lines[$i] = "$key=$val"; return } }
  [void]$lines.Add("$key=$val")
}
function Get-ServerRcon($id) {
  $f = Join-Path (Get-ServerDir $id) 'server.properties'
  $lines = @(); if (Test-Path -LiteralPath $f) { try { $lines = [IO.File]::ReadAllLines($f) } catch {} }
  $port = 0; [void][int]::TryParse((Get-PropValue $lines 'rcon.port'), [ref]$port)
  @{ enabled = ((Get-PropValue $lines 'enable-rcon') -eq 'true'); port = $port; pass = (Get-PropValue $lines 'rcon.password') }
}
function Test-PortFree($port) {
  try { $l = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Any, [int]$port); $l.Start(); $l.Stop(); $true } catch { $false }
}
function New-RconPassword {
  $b = New-Object byte[] 18
  $rng = New-Object Security.Cryptography.RNGCryptoServiceProvider; $rng.GetBytes($b); $rng.Dispose()
  [Convert]::ToBase64String($b) -replace '[^A-Za-z0-9]', 'x'
}
# Active RCON dans server.properties (mot de passe aleatoire, port libre) : c'est ce qui permet d'envoyer des commandes meme apres avoir rouvert Moonlight
function Ensure-Rcon($id) {
  $sv = Get-ServerEntry $id
  $f = Join-Path (Get-ServerDir $id) 'server.properties'
  $lines = New-Object Collections.ArrayList
  if (Test-Path -LiteralPath $f) { foreach ($l in [IO.File]::ReadAllLines($f)) { [void]$lines.Add($l) } }
  $pass = Get-PropValue $lines 'rcon.password'
  if ($pass.Length -lt 12 -or $pass -notmatch '^[A-Za-z0-9]+$') { $pass = New-RconPassword }
  $gamePort = [int]$sv.port
  $gp = 0; if ([int]::TryParse((Get-PropValue $lines 'server-port'), [ref]$gp) -and $gp -gt 0) { $gamePort = $gp }
  $rp = 0; [void][int]::TryParse((Get-PropValue $lines 'rcon.port'), [ref]$rp)
  $taken = @()
  foreach ($o in @(Read-Servers)) { if ($o.id -ne $id) { $taken += ([int]((Get-ServerRcon $o.id).port)) } }
  if ($rp -lt 1024 -or $rp -gt 65535 -or $rp -eq $gamePort -or ($taken -contains $rp) -or -not (Test-PortFree $rp)) {
    $rp = 0
    for ($c = 25575; $c -lt 25800; $c++) {
      if ($c -eq $gamePort -or ($taken -contains $c)) { continue }
      if (Test-PortFree $c) { $rp = $c; break }
    }
    if ($rp -eq 0) { throw 'Aucun port libre pour la commande à distance (RCON).' }
  }
  Set-PropLine $lines 'enable-rcon' 'true'
  Set-PropLine $lines 'rcon.port' ([string]$rp)
  Set-PropLine $lines 'rcon.password' $pass
  Set-PropLine $lines 'broadcast-rcon-to-ops' 'false'
  [IO.File]::WriteAllLines($f, [string[]]$lines.ToArray(), (New-Object Text.UTF8Encoding($false)))
}
function Start-ServerProc($id) {
  $sv = Get-ServerEntry $id
  if (Get-ServerPid $id) { return }
  foreach ($o in @(Read-Servers)) {
    if ($o.id -ne $id -and [int]$o.port -eq [int]$sv.port -and (Get-ServerPid $o.id)) { throw "Le port $($sv.port) est déjà utilisé par « $($o.name) », qui tourne en ce moment." }
  }
  $dir = Get-ServerDir $id
  if (-not (Test-Path (Join-Path $dir 'server.jar'))) { throw 'server.jar est introuvable dans le dossier du serveur.' }
  $java = (Ensure-Java ([int]$sv.java)) -replace 'javaw\.exe$', 'java.exe'
  Ensure-Rcon $id
  $log = Join-Path $dir 'console.log'
  if ((Test-Path $log) -and (Get-Item $log).Length -gt 5MB) { Remove-Item $log -Force -ErrorAction SilentlyContinue }
  $enc = New-Object Text.UTF8Encoding($false)
  [IO.File]::AppendAllText($log, "`r`n--- Démarrage du serveur (" + (Get-Date -Format 'HH:mm:ss') + ") ---`r`n", $enc)
  $ram = [Math]::Min(32, [Math]::Max(1, [int]$sv.ram))
  $psi = New-Object Diagnostics.ProcessStartInfo
  $psi.FileName = $env:ComSpec
  $psi.Arguments = '/c ""' + $java + '" -Xms512M -Xmx' + $ram + 'G -Dfile.encoding=UTF-8 -jar server.jar nogui >> console.log 2>&1"'
  $psi.WorkingDirectory = $dir
  $psi.UseShellExecute = $false
  $psi.CreateNoWindow = $true
  $p = [Diagnostics.Process]::Start($psi)
  $st = ''; try { $st = [string]$p.StartTime.ToUniversalTime().Ticks } catch {}
  [IO.File]::WriteAllText((Join-Path $dir 'moonlight.state'), (ConvertTo-Json -InputObject @{ pid = $p.Id; start = $st } -Compress), $enc)
}
# --- RCON ---
function Read-Exact($st, $n) {
  $buf = New-Object byte[] $n; $got = 0
  while ($got -lt $n) {
    $k = $st.Read($buf, $got, $n - $got)
    if ($k -le 0) { throw 'Connexion RCON fermée.' }
    $got += $k
  }
  , $buf
}
function Write-RconPacket($st, $reqId, $type, $body) {
  $b = [Text.Encoding]::UTF8.GetBytes([string]$body)
  $ms = New-Object IO.MemoryStream; $bw = New-Object IO.BinaryWriter($ms)
  $bw.Write([int](10 + $b.Length)); $bw.Write([int]$reqId); $bw.Write([int]$type)
  $bw.Write($b); $bw.Write([byte]0); $bw.Write([byte]0); $bw.Flush()
  $arr = $ms.ToArray(); $st.Write($arr, 0, $arr.Length); $st.Flush()
}
function Read-RconPacket($st) {
  $h = Read-Exact $st 4; $len = [BitConverter]::ToInt32($h, 0)
  if ($len -lt 10 -or $len -gt 16384) { throw 'Réponse RCON invalide.' }
  $d = Read-Exact $st $len
  @{ id = [BitConverter]::ToInt32($d, 0); type = [BitConverter]::ToInt32($d, 4); body = [Text.Encoding]::UTF8.GetString($d, 8, $len - 10) }
}
function Send-Rcon($id, $cmd) {
  $rc = Get-ServerRcon $id
  if (-not $rc.enabled -or $rc.port -lt 1024 -or -not $rc.pass) { throw "La commande à distance (RCON) n'est pas activée : redémarre le serveur pour la réactiver." }
  $c = New-Object Net.Sockets.TcpClient
  try {
    $ar = $c.BeginConnect('127.0.0.1', [int]$rc.port, $null, $null)
    if (-not $ar.AsyncWaitHandle.WaitOne(3000)) { throw 'Le serveur ne répond pas encore (il démarre peut-être). Réessaie dans quelques secondes.' }
    try { $c.EndConnect($ar) } catch { throw 'Le serveur ne répond pas encore (il démarre peut-être). Réessaie dans quelques secondes.' }
    $c.ReceiveTimeout = 6000; $c.SendTimeout = 6000
    $st = $c.GetStream()
    Write-RconPacket $st 1 3 $rc.pass
    $a = Read-RconPacket $st
    if ($a.id -eq -1) { throw 'Mot de passe RCON refusé : redémarre le serveur.' }
    Write-RconPacket $st 2 2 $cmd
    $out = ''
    try { $x = Read-RconPacket $st; $out = [string]$x.body } catch { if ($cmd -ne 'stop') { throw } }
    $out
  } finally { $c.Close() }
}
function Stop-ServerProc($id, $force) {
  $null = Get-ServerEntry $id
  $procId = Get-ServerPid $id
  if (-not $procId) { return }
  if ($force) { Stop-Tree $procId; return }
  try { [void](Send-Rcon $id 'stop') } catch { throw "Impossible d'arrêter proprement le serveur pour l'instant ($($_.Exception.Message)) Utilise « Forcer l'arrêt » si besoin." }
}
function Send-ServerCommand($id, $cmd) {
  $null = Get-ServerEntry $id
  if (-not (Get-ServerPid $id)) { throw "Le serveur n'est pas démarré." }
  $c = ([string]$cmd) -replace '[\r\n]', ' '
  if ($c.Length -gt 500) { $c = $c.Substring(0, 500) }
  if (-not $c.Trim()) { return '' }
  if ($c.StartsWith('/')) { $c = $c.Substring(1) }
  Send-Rcon $id $c
}
function Remove-Server($id) {
  $null = Get-ServerEntry $id
  if (Get-ServerPid $id) { throw 'Arrête le serveur avant de le supprimer.' }
  $dir = Get-ServerDir $id
  if (Test-Path -LiteralPath $dir) {
    try { Remove-Item -LiteralPath $dir -Recurse -Force } catch { throw "Impossible de supprimer le dossier du serveur (fichier utilisé ?) : $($_.Exception.Message)" }
  }
  Write-Servers (@(Read-Servers) | Where-Object { $_.id -ne $id })
}
function Open-ServerFolder($id) {
  $null = Get-ServerEntry $id
  Start-Process explorer.exe -ArgumentList ('"' + (Get-ServerDir $id) + '"')
}

# ---------- Console (console.log = tout ce que le serveur affiche) ----------
function Read-ServerConsole($id, $pos) {
  $null = Get-ServerEntry $id
  $f = Join-Path (Get-ServerDir $id) 'console.log'
  $isRun = [bool](Get-ServerPid $id)
  if (-not (Test-Path -LiteralPath $f)) { return @{ text = ''; pos = 0; running = $isRun } }
  $fs = New-Object IO.FileStream($f, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
  try {
    $len = $fs.Length; $at = [long]$pos
    if ($at -lt 0 -or $at -gt $len) { $at = [Math]::Max(0, $len - 20000) }
    elseif (($len - $at) -gt 200000) { $at = $len - 200000 }
    $fs.Position = $at
    $n = [int]($len - $at); $buf = New-Object byte[] $n
    $got = 0; if ($n -gt 0) { $got = $fs.Read($buf, 0, $n) }
    @{ text = [Text.Encoding]::UTF8.GetString($buf, 0, $got); pos = ($at + $got); running = $isRun }
  } finally { $fs.Dispose() }
}

# ---------- Fichiers ----------
function Get-ServerFiles($id, $rel) {
  $null = Get-ServerEntry $id
  $dir = Resolve-ServerPath $id $rel
  if (-not (Test-Path -LiteralPath $dir -PathType Container)) { throw 'Dossier introuvable.' }
  $items = @()
  foreach ($e in (Get-ChildItem -LiteralPath $dir -Force | Sort-Object @{ Expression = { -not $_.PSIsContainer } }, Name)) {
    $sz = 0; if (-not $e.PSIsContainer) { $sz = [long]$e.Length }
    $items += @{ name = [string]$e.Name; dir = [bool]$e.PSIsContainer; size = $sz }
  }
  @{ path = (([string]$rel).Replace('\', '/').Trim('/')); files = $items }
}
function Read-ServerFile($id, $rel) {
  $null = Get-ServerEntry $id
  $f = Resolve-ServerPath $id $rel
  if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { throw 'Fichier introuvable.' }
  $fi = Get-Item -LiteralPath $f
  $editable = $true; $trunc = $false
  $ms = New-Object IO.MemoryStream
  if ($f -like '*.gz') {
    if ($fi.Length -gt 30MB) { throw 'Archive trop grosse pour être lue ici.' }
    $fs = [IO.File]::OpenRead($f)
    $gz = New-Object IO.Compression.GZipStream($fs, [IO.Compression.CompressionMode]::Decompress)
    try { $gz.CopyTo($ms) } finally { $gz.Dispose(); $fs.Dispose() }
    $editable = $false
  } else {
    $fs = New-Object IO.FileStream($f, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
    try {
      if ($fs.Length -gt 2MB) { $fs.Position = $fs.Length - 1MB; $editable = $false; $trunc = $true }
      $fs.CopyTo($ms)
    } finally { $fs.Dispose() }
  }
  $bytes = $ms.ToArray()
  if ($bytes.Length -gt 2MB) {
    $tail = New-Object byte[] 1MB; [Array]::Copy($bytes, $bytes.Length - 1MB, $tail, 0, 1MB); $bytes = $tail; $trunc = $true; $editable = $false
  }
  if ([Array]::IndexOf([byte[]]$bytes, [byte]0) -ge 0) { throw "Ce fichier n'est pas un fichier texte." }
  @{ text = [Text.Encoding]::UTF8.GetString($bytes); editable = $editable; truncated = $trunc }
}
function Write-ServerFile($id, $rel, $text) {
  $null = Get-ServerEntry $id
  $f = Resolve-ServerPath $id $rel
  if ($f -match '\.(jar|gz|exe|dll|zip|dat|mca)$') { throw 'Ce type de fichier ne peut pas être modifié ici.' }
  if (([string]$text).Length -gt 2000000) { throw 'Texte trop long (2 Mo maximum).' }
  if (-not (Test-Path -LiteralPath (Split-Path $f))) { throw 'Dossier introuvable.' }
  [IO.File]::WriteAllText($f, [string]$text, (New-Object Text.UTF8Encoding($false)))
}
function Remove-ServerPath($id, $rel) {
  $null = Get-ServerEntry $id
  if (Get-ServerPid $id) { throw 'Arrête le serveur avant de supprimer des fichiers.' }
  $f = Resolve-ServerPath $id $rel
  if ($f -eq (Get-ServerDir $id)) { throw 'Impossible de supprimer le dossier du serveur ici.' }
  if (-not (Test-Path -LiteralPath $f)) { throw 'Fichier introuvable.' }
  try { Remove-Item -LiteralPath $f -Recurse -Force } catch { throw "Suppression impossible : $($_.Exception.Message)" }
}

# ---------- Logs ----------
function Get-ServerLogs($id) {
  $null = Get-ServerEntry $id
  $dir = Get-ServerDir $id
  $out = @()
  $c = Join-Path $dir 'console.log'
  if (Test-Path -LiteralPath $c) { $out += @{ path = 'console.log'; name = 'Console (tout ce que le serveur a affiché)'; size = [long](Get-Item -LiteralPath $c).Length; time = (Get-Item -LiteralPath $c).LastWriteTime.ToString('yyyy-MM-dd HH:mm') } }
  $found = @()
  foreach ($sub in @('logs', 'crash-reports')) {
    $d = Join-Path $dir $sub
    if (Test-Path -LiteralPath $d) { $found += @(Get-ChildItem -LiteralPath $d -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '\.(log|gz|txt)$' } | ForEach-Object { @{ f = $_; sub = $sub } }) }
  }
  $sorted = @($found | Sort-Object { $_.f.LastWriteTime } -Descending | Select-Object -First 60)
  $first = $sorted | Where-Object { $_.f.Name -eq 'latest.log' } | Select-Object -First 1
  if ($first) { $out += @{ path = 'logs/latest.log'; name = 'latest.log (journal actuel)'; size = [long]$first.f.Length; time = $first.f.LastWriteTime.ToString('yyyy-MM-dd HH:mm') } }
  foreach ($x in $sorted) {
    if ($x.f.Name -eq 'latest.log') { continue }
    $label = $x.f.Name; if ($x.sub -eq 'crash-reports') { $label = 'Crash : ' + $x.f.Name }
    $out += @{ path = ($x.sub + '/' + $x.f.Name); name = $label; size = [long]$x.f.Length; time = $x.f.LastWriteTime.ToString('yyyy-MM-dd HH:mm') }
  }
  $out
}

# ---------- Mods / plugins ----------
function Get-ServerModsDir($id) {
  $sv = Get-ServerEntry $id
  $sub = $null
  if ($sv.type -eq 'fabric') { $sub = 'mods' } elseif ($sv.type -eq 'paper') { $sub = 'plugins' }
  if (-not $sub) { return $null }
  $d = Join-Path (Get-ServerDir $id) $sub
  New-Item -ItemType Directory $d -Force | Out-Null
  $d
}
function Safe-ServerModName($n) {
  $n = [IO.Path]::GetFileName([string]$n)
  if ($n -notmatch '^[\w .()+\-\[\]]+\.jar(\.disabled)?$') { throw 'Nom de fichier invalide : seuls les fichiers .jar sont acceptés.' }
  $n
}
function Get-ServerMods($id) {
  $sv = Get-ServerEntry $id
  $d = Get-ServerModsDir $id
  if (-not $d) { return @{ supported = $false; kind = ''; type = [string]$sv.type; mods = @() } }
  $kind = if ($sv.type -eq 'fabric') { 'mods' } else { 'plugins' }
  $l = @()
  foreach ($f in (Get-ChildItem -LiteralPath $d -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '\.jar(\.disabled)?$' } | Sort-Object Name)) {
    $l += @{ name = [string]$f.Name; size = [long]$f.Length; enabled = ($f.Name -notmatch '\.disabled$') }
  }
  @{ supported = $true; kind = $kind; type = [string]$sv.type; mods = $l }
}
function Save-ServerMod($id, $name, $stream) {
  $d = Get-ServerModsDir $id
  if (-not $d) { throw "Ce type de serveur n'accepte pas de mods ni de plugins." }
  $n = Safe-ServerModName $name
  if ($n -match '\.disabled$') { throw 'Choisis un fichier .jar.' }
  $dst = Join-Path $d $n; $part = $dst + '.part'
  $fs = [IO.File]::Create($part)
  try { $stream.CopyTo($fs) } finally { $fs.Dispose() }
  Move-Item -LiteralPath $part -Destination $dst -Force
  $n
}
function Toggle-ServerMod($id, $name) {
  $d = Get-ServerModsDir $id; if (-not $d) { throw 'Pas de mods pour ce serveur.' }
  $n = Safe-ServerModName $name; $f = Join-Path $d $n
  if (-not (Test-Path -LiteralPath $f)) { throw 'Fichier introuvable.' }
  if ($n -match '\.disabled$') { Rename-Item -LiteralPath $f -NewName ($n -replace '\.disabled$', '') -Force }
  else { Rename-Item -LiteralPath $f -NewName ($n + '.disabled') -Force }
}
function Remove-ServerMod($id, $name) {
  $d = Get-ServerModsDir $id; if (-not $d) { throw 'Pas de mods pour ce serveur.' }
  $n = Safe-ServerModName $name; $f = Join-Path $d $n
  try { Remove-Item -LiteralPath $f -Force } catch { throw "Suppression impossible (le serveur utilise peut-être ce fichier) : $($_.Exception.Message)" }
}

# ---------- Adresse (IP) du serveur ----------
# Port reellement utilise : celui de server.properties s'il a ete modifie dans l'onglet Fichiers
function Get-ServerRealPort($id) {
  $sv = Get-ServerEntry $id; $port = [int]$sv.port
  $f = Join-Path (Get-ServerDir $id) 'server.properties'
  if (Test-Path -LiteralPath $f) {
    try { foreach ($l in [IO.File]::ReadAllLines($f)) { if ($l -match '^\s*server-port\s*=\s*(\d{2,5})\s*$') { $port = [int]$Matches[1] } } } catch {}
  }
  $port
}
function Get-LocalIps {
  $out = @()
  try {
    foreach ($n in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
      $kind = [string]$n.NetworkInterfaceType
      if ([string]$n.OperationalStatus -ne 'Up' -or $kind -eq 'Loopback' -or $kind -eq 'Tunnel') { continue }
      foreach ($a in $n.GetIPProperties().UnicastAddresses) {
        if ($a.Address.AddressFamily -eq 'InterNetwork') {
          $ip = $a.Address.ToString()
          if (-not $ip.StartsWith('169.254.')) { $out += @{ ip = $ip; name = [string]$n.Name } }
        }
      }
    }
  } catch {}
  $out
}
function Get-ServerNet($id) { @{ port = (Get-ServerRealPort $id); lan = @(Get-LocalIps) } }
function Get-PublicIp {
  $t = ([string](Get-Text 'https://api.ipify.org')).Trim()
  if ($t -notmatch '^[0-9a-fA-F:.]{3,45}$') { throw "Impossible de lire ton adresse IP publique." }
  $t
}
