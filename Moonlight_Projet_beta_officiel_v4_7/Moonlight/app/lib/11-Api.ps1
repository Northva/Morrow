# =============================================================
# Api
# Actions appelées par l'interface + serveur HTTP (fichiers de web/ et /api/...)
# =============================================================

# ---------- API ----------
function Invoke-Api($name, $b) {
  $r = $null
  switch ($name) {
    'ping' { $S.ping = Get-Date; $S.pinged = $true; $r = @{ ok = $true } }
    'bye' { $S.bye = Get-Date; $r = @{ ok = $true } }
    'log' {
      $since = [int]$b.since; $c = $S.log.Count; if ($since -gt $c) { $since = 0 }
      $lines = New-Object Collections.ArrayList
      for ($i = $since; $i -lt $c; $i++) { [void]$lines.Add([string]$S.log[$i]) }
      $r = @{ lines = @($lines.ToArray()); next = $c }
    }
    'versions' { $r = @(Get-Manifest | ForEach-Object { @{ id = $_.id; type = $_.type } }) }
    'login' { $r = Login-Microsoft }
    'session' { $r = Restore-Session }
    'getSettings' { $h = Read-Settings; $h['hasKey'] = [bool](Get-CfKey); $h['updateUrl'] = Get-UpdateUrl; $h['hasWallpaper'] = [bool](@(Get-WallpaperList).Count); $r = $h }
    'saveSettings' { Save-Settings $b; $r = @{ ok = $true } }
    'logout' { $r = Logout-Microsoft }
    'launch' {
      if ($S.launching) { throw 'Un lancement est déjà en cours.' }
      $S.launching = $true
      try { $null = Start-Game $b } finally { $S.launching = $false }
      $r = @{ ok = $true }
    }
    'search' { $r = @(Search-Packs $b) }
    'install' { $r = Install-Item $b }
    'instances' { $r = @(Read-Inst) }
    'createInstance' { $r = Add-Inst $b.name $b.version $b.loader $b.vtype }
    'deleteInstance' {
      if ($b.id -notmatch '^[0-9a-f]+$') { throw 'Instance invalide.' }
      Write-Inst @(@(Read-Inst) | Where-Object { $_.id -ne $b.id })
      Remove-Item (Join-Path $ROOT "instances\$($b.id)") -Recurse -Force -ErrorAction SilentlyContinue
      $r = @{ ok = $true }
    }
    'updateInstance' { $r = Update-Inst $b }
    'listMods' { $r = @(List-Mods $b.id) }
    'deleteMod' { Remove-Mod $b.id $b.name; $r = @{ ok = $true } }
    'toggleMod' { $r = @{ name = (Toggle-Mod $b.id $b.name) } }
    'openFolder' { Open-InstFolder $b.id $b.sub; $r = @{ ok = $true } }
    'checkUpdate' { $r = Check-Update }
    'openUpdate' { Open-UpdatePage; $r = @{ ok = $true } }
    'serverList' { $r = @{ servers = @(Get-ServerList) } }
    'serverCreate' { $r = New-Server $b }
    'serverFromPack' { $r = New-ServerFromModpack $b }
    'serverStart' { Start-ServerProc $b.id; $r = @{ ok = $true } }
    'serverStop' { Stop-ServerProc $b.id ([bool]$b.force); $r = @{ ok = $true } }
    'serverCommand' { $r = @{ ok = $true; output = [string](Send-ServerCommand $b.id $b.cmd) } }
    'serverConsole' { $r = Read-ServerConsole $b.id $b.pos }
    'serverDelete' { Remove-Server $b.id; $r = @{ ok = $true } }
    'serverFiles' { $r = Get-ServerFiles $b.id $b.path }
    'serverRead' { $r = Read-ServerFile $b.id $b.path }
    'serverWrite' { Write-ServerFile $b.id $b.path $b.text; $r = @{ ok = $true } }
    'serverRemove' { Remove-ServerPath $b.id $b.path; $r = @{ ok = $true } }
    'serverMods' { $r = Get-ServerMods $b.id }
    'serverToggleMod' { Toggle-ServerMod $b.id $b.name; $r = @{ ok = $true } }
    'serverDeleteMod' { Remove-ServerMod $b.id $b.name; $r = @{ ok = $true } }
    'serverLogs' { $r = @{ logs = @(Get-ServerLogs $b.id) } }
    'serverOpen' { Open-ServerFolder $b.id; $r = @{ ok = $true } }
    'serverNet' { $r = Get-ServerNet $b.id }
    'publicIp' { $r = @{ ip = (Get-PublicIp) } }
    'setUpdateUrl' { $r = @{ url = (Set-UpdateUrl $b.url) } }
    'installUpdate' { Install-Update; $r = @{ ok = $true } }
    'restartApp' { Restart-App; $r = @{ ok = $true } }
    'wallpapers' { $r = @{ items = @(Get-WallpaperList); wallpaper = [string](Read-Settings)['wallpaper'] } }
    'removeWallpaper' { Remove-Wallpaper $b.id; $r = @{ ok = $true } }
    'setKey' { Set-Content (Join-Path $ROOT 'curseforge.key') ([string]$b.key).Trim() -Encoding ASCII; $r = @{ ok = $true } }
    default { throw "Action inconnue : $name" }
  }
  return , $r
}

# ---------- Fichiers du dossier web/ ----------
$MIME = @{
  '.html' = 'text/html; charset=utf-8'; '.css' = 'text/css; charset=utf-8'
  '.js' = 'application/javascript; charset=utf-8'; '.svg' = 'image/svg+xml'
  '.png' = 'image/png'; '.ico' = 'image/x-icon'
}
# Renvoie le chemin complet d'un fichier de web/ ou $null (jamais en dehors de web/)
function Resolve-WebFile($urlPath) {
  try {
    $rootFull = [IO.Path]::GetFullPath($WEB).TrimEnd('\') + '\'
    $full = [IO.Path]::GetFullPath((Join-Path $WEB ($urlPath.TrimStart('/').Replace('/', '\'))))
  } catch { return $null }
  if (-not $full.StartsWith($rootFull, [StringComparison]::OrdinalIgnoreCase)) { return $null }
  if (-not $MIME.ContainsKey([IO.Path]::GetExtension($full).ToLower())) { return $null }
  if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { return $null }
  $full
}

# ---------- Requete HTTP ----------
function Handle-Request($ctx) {
  $res = $ctx.Response; $bytes = [byte[]]@()
  try {
    $path = $ctx.Request.Url.AbsolutePath
    if ($path.StartsWith('/api/')) {
      if ($ctx.Request.Headers['X-Moonlight'] -ne '1') { throw 'Accès refusé.' }
      if ($path -eq '/api/addMod') {
        $n = Save-ModUpload $ctx.Request.QueryString['id'] $ctx.Request.QueryString['name'] $ctx.Request.InputStream
        $bytes = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject @{ name = $n } -Compress)); $res.ContentType = 'application/json; charset=utf-8'
        try { $res.ContentLength64 = $bytes.Length; $res.OutputStream.Write($bytes, 0, $bytes.Length) } catch {}
        try { $res.Close() } catch {}
        return
      }
      if ($path -eq '/api/addServerMod') {
        $n = Save-ServerMod $ctx.Request.QueryString['id'] $ctx.Request.QueryString['name'] $ctx.Request.InputStream
        $bytes = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject @{ name = $n } -Compress)); $res.ContentType = 'application/json; charset=utf-8'
        try { $res.ContentLength64 = $bytes.Length; $res.OutputStream.Write($bytes, 0, $bytes.Length) } catch {}
        try { $res.Close() } catch {}
        return
      }
      if ($path -eq '/api/setWallpaper') {
        $v = Save-Wallpaper $ctx.Request.QueryString['name'] $ctx.Request.InputStream
        $bytes = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $v -Compress)); $res.ContentType = 'application/json; charset=utf-8'
        try { $res.ContentLength64 = $bytes.Length; $res.OutputStream.Write($bytes, 0, $bytes.Length) } catch {}
        try { $res.Close() } catch {}
        return
      }
      $raw = ''
      if ($ctx.Request.HasEntityBody) { $sr = New-Object IO.StreamReader($ctx.Request.InputStream, [Text.Encoding]::UTF8); $raw = $sr.ReadToEnd() }
      $body = if ($raw) { $raw | ConvertFrom-Json } else { [pscustomobject]@{} }
      $out = Invoke-Api $path.Substring(5) $body
      $bytes = [Text.Encoding]::UTF8.GetBytes((Out-Json $out)); $res.ContentType = 'application/json; charset=utf-8'
    } elseif ($path -match '^/user/wallpaper/([0-9a-f]{10})$') {
      $wf = Get-WallpaperFile $Matches[1]
      if ($wf) {
        $bytes = [IO.File]::ReadAllBytes($wf)
        $res.ContentType = @{ '.png' = 'image/png'; '.jpg' = 'image/jpeg'; '.gif' = 'image/gif'; '.webp' = 'image/webp' }[[IO.Path]::GetExtension($wf).ToLower()]
        $res.Headers['Cache-Control'] = 'private, max-age=86400'
      } else { $res.StatusCode = 404 }
    } else {
      if ($path -eq '/') { $path = '/index.html' }
      $file = Resolve-WebFile $path
      if ($file) {
        $bytes = [IO.File]::ReadAllBytes($file)
        $res.ContentType = $MIME[[IO.Path]::GetExtension($file).ToLower()]
        $res.Headers['Cache-Control'] = 'no-store'
      } else { $res.StatusCode = 404 }
    }
  } catch {
    $res.StatusCode = 500; $res.ContentType = 'application/json; charset=utf-8'
    $bytes = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject @{ error = $_.Exception.Message } -Compress))
  }
  try { $res.ContentLength64 = $bytes.Length; $res.OutputStream.Write($bytes, 0, $bytes.Length) } catch {}
  try { $res.Close() } catch {}
}
