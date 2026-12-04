# =============================================================
# Network
# Téléchargements (texte, JSON, fichiers, lots en parallèle)
# Chaque téléchargement est retenté, écrit dans un fichier .part puis déplacé :
# une coupure réseau ne laisse jamais de fichier à moitié téléchargé.
# =============================================================

$UA = 'moonlight-launcher/0.4'

# ---------- Aides ----------
function Get-NetError($e) {
  $x = $e.Exception
  while ($x.InnerException) { $x = $x.InnerException }
  return $x.Message
}
# Faux pour une erreur definitive (404, 403...) : inutile de recommencer
function Test-Retry($e) {
  $x = $e.Exception
  while ($x.InnerException) { $x = $x.InnerException }
  try {
    if ($x.Response) {
      $c = [int]$x.Response.StatusCode
      if ($c -ge 400 -and $c -lt 500 -and $c -ne 408 -and $c -ne 429) { return $false }
    }
  } catch {}
  return $true
}

# ---------- Reseau ----------
function Get-Text($url, $h) {
  $last = $null
  for ($try = 1; $try -le 3; $try++) {
    $wc = New-Object Net.WebClient; $wc.Encoding = [Text.Encoding]::UTF8
    $wc.Headers['User-Agent'] = $UA
    if ($h) { foreach ($k in $h.Keys) { $wc.Headers[$k] = $h[$k] } }
    try { return $wc.DownloadString($url) }
    catch { $last = $_; if (-not (Test-Retry $_)) { break } }
    finally { $wc.Dispose() }
    Start-Sleep -Milliseconds (600 * $try)
  }
  throw ('Impossible de joindre ' + $url + ' : ' + (Get-NetError $last))
}
function Get-Json($url, $h) { Get-Text $url $h | ConvertFrom-Json }
# Version liste : PS 5.1 renvoie un tableau JSON comme un seul objet, on le déroule élément par élément.
function Get-JsonList($url, $h) { $r = Get-Json $url $h; $out = @(); foreach ($x in $r) { $out += $x }; ,$out }

function Get-File($url, $path) {
  $dir = Split-Path $path
  if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory $dir -Force | Out-Null }
  $part = $path + '.part'; $last = $null
  for ($try = 1; $try -le 4; $try++) {
    try {
      $req = [Net.HttpWebRequest]::Create($url)
      $req.UserAgent = $UA; $req.Timeout = 30000; $req.ReadWriteTimeout = 30000
      $req.AllowAutoRedirect = $true; $req.AutomaticDecompression = [Net.DecompressionMethods]'GZip,Deflate'
      $resp = $req.GetResponse()
      try {
        $src = $resp.GetResponseStream(); $dst = [IO.File]::Create($part)
        try { $src.CopyTo($dst) } finally { $dst.Dispose(); $src.Dispose() }
      } finally { $resp.Close() }
      Move-Item -LiteralPath $part -Destination $path -Force
      return
    } catch {
      $last = $_
      Remove-Item -LiteralPath $part -Force -ErrorAction SilentlyContinue
      if (-not (Test-Retry $_)) { break }
      Start-Sleep -Milliseconds (500 * $try * $try)
    }
  }
  throw ('Impossible de télécharger ' + (Split-Path $path -Leaf) + ' (' + $url + ') : ' + (Get-NetError $last))
}

# Telecharge beaucoup de fichiers en parallele (16 a la fois), avec nouvelle tentative pour les echecs
function Get-Many($items, $label) {
  $total = @($items).Count; if ($total -eq 0) { return }
  $q = New-Object Collections.Queue; foreach ($it in $items) { $q.Enqueue($it) }
  $active = New-Object Collections.ArrayList; $n = 0; $fail = New-Object Collections.ArrayList
  while ($q.Count -gt 0 -or $active.Count -gt 0) {
    while ($q.Count -gt 0 -and $active.Count -lt 16) {
      $it = $q.Dequeue(); $d = Split-Path $it.path
      if (-not (Test-Path $d)) { New-Item -ItemType Directory $d -Force | Out-Null }
      $tmp = $it.path + '.part'
      $wc = New-Object Net.WebClient; $wc.Headers['User-Agent'] = $UA
      try { $task = $wc.DownloadFileTaskAsync($it.url, $tmp) }
      catch { $wc.Dispose(); [void]$fail.Add($it); $n++; continue }
      [void]$active.Add(@{ wc = $wc; task = $task; item = $it; tmp = $tmp; t0 = (Get-Date) })
    }
    foreach ($a in @($active)) {
      if (-not $a.task.IsCompleted) {
        # connexion bloquee : on l'annule, elle sera retentee plus bas
        if (((Get-Date) - $a.t0).TotalSeconds -gt 90) { try { $a.wc.CancelAsync() } catch {} }
        continue
      }
      $ok = -not ($a.task.IsFaulted -or $a.task.IsCanceled)
      $a.wc.Dispose()
      if ($ok) { try { Move-Item -LiteralPath $a.tmp -Destination $a.item.path -Force } catch { $ok = $false } }
      if (-not $ok) { Remove-Item -LiteralPath $a.tmp -Force -ErrorAction SilentlyContinue; [void]$fail.Add($a.item) }
      $active.Remove($a); $n++
      if ($n % 25 -eq 0 -or $n -eq $total) { Log "Téléchargement $label : $n/$total" }
    }
    Start-Sleep -Milliseconds 15
  }
  if ($fail.Count -eq 0) { return }
  Log ("Nouvelle tentative pour " + $fail.Count + " fichier(s)…")
  $bad = 0; $msg = $null
  foreach ($f in $fail) {
    try { Get-File $f.url $f.path }
    catch { $bad++; if (-not $msg) { $msg = $_.Exception.Message }; if ($bad -ge 3) { break } }
  }
  if ($bad -gt 0) { throw ("Téléchargement interrompu ($label). " + $msg + " Vérifie ta connexion Internet, ton pare-feu ou ton antivirus, puis relance.") }
}
