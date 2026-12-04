# =============================================================
# Mods
# Modifier une instance, gérer ses mods, vérifier les mises à jour de Moonlight
# =============================================================

# ---------- Instance : dossiers et noms de fichiers surs ----------
function Get-InstDir($id) {
  if ([string]$id -notmatch '^[0-9a-f]+$') { throw 'Instance invalide.' }
  $d = Join-Path $ROOT "instances\$id"
  if (-not (Test-Path $d)) { throw 'Instance introuvable.' }
  $d
}
function Get-ModsDir($id) { $m = Join-Path (Get-InstDir $id) 'mods'; New-Item -ItemType Directory $m -Force | Out-Null; $m }
function Safe-ModName($n) {
  $n = [IO.Path]::GetFileName([string]$n)
  if (-not $n -or $n -notmatch '(?i)\.jar(\.disabled)?$' -or $n -match '[\\/:*?"<>|]') { throw 'Nom de mod invalide (fichier .jar attendu).' }
  $n
}

# ---------- Modifier une instance ----------
function Update-Inst($b) {
  $null = Get-InstDir $b.id
  $name = ([string]$b.name).Trim()
  if (-not $name) { throw 'Donne un nom à l instance.' }
  if (-not [string]$b.version) { throw 'Choisis une version.' }
  if (@('vanilla', 'fabric', 'forge', 'neoforge', 'quilt') -notcontains [string]$b.loader) { throw 'Loader invalide.' }
  $out = $null; $all = @()
  foreach ($i in @(Read-Inst)) {
    if ($i.id -eq $b.id) {
      Set-Prop $i 'name' $name; Set-Prop $i 'version' ([string]$b.version); Set-Prop $i 'loader' ([string]$b.loader)
      if ($b.vtype) { Set-Prop $i 'vtype' ([string]$b.vtype) }
      $out = $i
    }
    $all += $i
  }
  Write-Inst $all
  $out
}

# ---------- Mods d'une instance ----------
function List-Mods($id) {
  $d = Get-ModsDir $id
  @(Get-ChildItem -LiteralPath $d -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '(?i)\.jar(\.disabled)?$' } | Sort-Object Name | ForEach-Object {
    @{ name = $_.Name; size = [int64]$_.Length; enabled = ($_.Name -notmatch '(?i)\.disabled$') } })
}
function Remove-Mod($id, $name) {
  $f = Join-Path (Get-ModsDir $id) (Safe-ModName $name)
  Remove-Item -LiteralPath $f -Force -ErrorAction Stop
}
function Toggle-Mod($id, $name) {
  $d = Get-ModsDir $id; $n = Safe-ModName $name; $f = Join-Path $d $n
  if (-not (Test-Path -LiteralPath $f)) { throw 'Mod introuvable.' }
  $new = if ($n -match '(?i)\.disabled$') { $n -replace '(?i)\.disabled$', '' } else { $n + '.disabled' }
  $dst = Join-Path $d $new
  if (Test-Path -LiteralPath $dst) { Remove-Item -LiteralPath $dst -Force }
  Move-Item -LiteralPath $f -Destination $dst
  $new
}
# Ajout d'un fichier .jar envoye par l'interface (corps brut de la requete)
function Save-ModUpload($id, $name, $stream) {
  $d = Get-ModsDir $id; $n = Safe-ModName $name
  $dst = Join-Path $d $n; $part = $dst + '.part'
  $fs = [IO.File]::Create($part)
  try { $stream.CopyTo($fs) } finally { $fs.Dispose() }
  Move-Item -LiteralPath $part -Destination $dst -Force
  $n
}
function Open-InstFolder($id, $sub) {
  $d = if ($sub -eq 'mods') { Get-ModsDir $id } else { Get-InstDir $id }
  Start-Process explorer.exe -ArgumentList ('"' + $d + '"')
}

# ---------- Mises a jour de Moonlight ----------
# app\version.txt        : version installee (ex. 2.0)
# update-url.txt         : adresse du fichier update.json (reglable dans Reglages, gardee dans %APPDATA%\.moonlight)
# update.json            : {"version":"2.1","minVersion":"2.0","url":"https://...(page)","zip":"https://.../Moonlight.zip","sha256":"...","notes":"..."}
function Get-AppVersion { $f = Join-Path (Split-Path $WEB) 'version.txt'; if (Test-Path $f) { return (Get-Content $f -Raw).Trim() }; '0.0' }
# Accepte aussi un lien github.com/.../blob/... (page) et le transforme en lien "raw" (le vrai fichier)
function Normalize-UpdateUrl($u) {
  $u = ([string]$u).Trim()
  if ($u -match '^https://github\.com/([^/]+)/([^/]+)/blob/(.+)$') { return "https://raw.githubusercontent.com/$($Matches[1])/$($Matches[2])/$($Matches[3])" }
  $u
}
function Get-UpdateUrl {
  foreach ($f in @((Join-Path $ROOT 'update-url.txt'), (Join-Path (Split-Path $WEB) 'update-url.txt'))) {
    if (Test-Path $f) {
      $u = Normalize-UpdateUrl ([IO.File]::ReadAllText($f).Trim([char[]]@(0xFEFF, 32, 13, 10, 9)))
      if ($u -match '^https://') { return $u }
    }
  }
  ''
}
function Set-UpdateUrl($u) {
  $u = Normalize-UpdateUrl $u; $f = Join-Path $ROOT 'update-url.txt'
  if (-not $u) { Remove-Item $f -Force -ErrorAction SilentlyContinue; return '' }
  if ($u -notmatch '^https://[^\s]+$') { throw "L'adresse doit commencer par https:// (exemple : https://raw.githubusercontent.com/TON-COMPTE/Moonlight/main/update.json)." }
  [IO.File]::WriteAllText($f, $u, (New-Object Text.UTF8Encoding($false)))
  $u
}
function Check-Update {
  $cur = Get-AppVersion; $u = Get-UpdateUrl
  if (-not $u) { return @{ enabled = $false; current = $cur } }
  try {
    $sep = if ($u.Contains('?')) { '&' } else { '?' }
    $txt = (Get-Text ($u + $sep + 't=' + [DateTime]::UtcNow.Ticks)).Trim([char[]]@(0xFEFF, 32, 13, 10, 9))
    $j = $txt | ConvertFrom-Json
  } catch {
    $m = $_.Exception.Message
    if ($m -match '404') { $m = "fichier update.json introuvable (404). Vérifie l'adresse, et que le dépôt est public." }
    elseif ($m -match 'Impossible de joindre') { $m = "serveur injoignable. Vérifie ta connexion Internet." }
    else { $m = "le fichier update.json n'est pas valide ($m)" }
    return @{ enabled = $true; current = $cur; error = "Vérification impossible : $m" }
  }
  $latest = [string]$j.version
  if (-not $latest) { return @{ enabled = $true; current = $cur; error = "Vérification impossible : update.json ne contient pas de champ ""version""." } }
  $newer = $false; $must = $false
  try { $newer = ([version]$latest -gt [version]$cur) } catch { return @{ enabled = $true; current = $cur; error = "Vérification impossible : version illisible ($latest). Utilise le format 2.1 ou 2.1.0." } }
  try { if ($j.minVersion) { $must = ([version][string]$j.minVersion -gt [version]$cur) } } catch {}
  $url = [string]$j.url; if ($url -notmatch '^https://') { $url = '' }
  $zip = [string]$j.zip; if ($zip -notmatch '^https://') { $zip = '' }
  $S.updateUrl = $url; $S.updateZip = $zip; $canInstall = ([bool]$zip -or [bool](Get-TreeInfo $url)); $S.updateSha = ([string]$j.sha256).Trim().ToLower(); $S.updateVer = $latest
  @{ enabled = $true; current = $cur; latest = $latest; available = ($newer -or $must); required = $must; url = $url; canInstall = $canInstall; notes = [string]$j.notes; address = $u }
}
function Open-UpdatePage {
  $t = if ($S.updateUrl) { $S.updateUrl } else { $S.updateZip }
  if (-not $t) { throw 'Aucune adresse de mise à jour.' }
  Start-Process ([string]$t)
}
# Lien de dossier GitHub (https://github.com/COMPTE/DEPOT/tree/BRANCHE/chemin) : Moonlight sait en lire le dossier app
function Get-TreeInfo($u) {
  $u = ([string]$u).Trim()
  if ($u -match '^https://github\.com/([^/]+)/([^/#?]+)/tree/([^/]+)(?:/(.*?))?/?$') { return @{ owner = $Matches[1]; repo = $Matches[2]; branch = $Matches[3]; path = [string]$Matches[4] } }
  if ($u -match '^https://github\.com/([^/]+)/([^/#?]+)') { return @{ owner = $Matches[1]; repo = ($Matches[2] -replace '\.git$', ''); branch = 'main'; path = '' } }
  # pas de lien utilisable dans update.json : on prend le depot qui heberge update.json lui-meme
  if ((Get-UpdateUrl) -match '^https://raw\.githubusercontent\.com/([^/]+)/([^/]+)/([^/]+)/') { return @{ owner = $Matches[1]; repo = $Matches[2]; branch = $Matches[3]; path = '' } }
  $null
}
# Telecharge la mise a jour (ZIP, ou dossier GitHub) et remplace les fichiers du dossier app (reglages, instances et cle CurseForge restent)
function Install-Update {
  $tree = Get-TreeInfo $S.updateUrl
  if (-not $S.updateZip -and -not $tree) { throw "Cette mise à jour n'a ni fichier ZIP ni dossier GitHub à installer automatiquement." }
  $app = Split-Path $WEB
  $tmp = Join-Path $env:TEMP ('moonlight-upd-' + [guid]::NewGuid().ToString('N'))
  $out = Join-Path $tmp 'x'
  New-Item -ItemType Directory $out -Force | Out-Null
  try {
    if ($S.updateZip) {
      $zip = Join-Path $tmp 'update.zip'
      Log 'Téléchargement de la mise à jour…'
      Get-File $S.updateZip $zip
      if ($S.updateSha) {
        $h = (Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash.ToLower()
        if ($h -ne $S.updateSha) { throw 'Le fichier téléchargé ne correspond pas à la signature (SHA-256) annoncée. Mise à jour annulée.' }
      }
      [IO.Compression.ZipFile]::ExtractToDirectory($zip, $out)
    } else {
      Log 'Lecture de la mise à jour sur GitHub…'
      $t = Get-Json ("https://api.github.com/repos/$($tree.owner)/$($tree.repo)/git/trees/$($tree.branch)?recursive=1")
      if ($t.truncated) { throw 'Le dépôt est trop gros pour être lu automatiquement. Utilise un ZIP dans une release.' }
      # on cherche tout seul le dossier app (celui qui contient Moonlight.ps1), peu importe son emplacement dans le depot
      $cands = @($t.tree | Where-Object { $_.type -eq 'blob' -and ($_.path -eq 'app/Moonlight.ps1' -or $_.path.EndsWith('/app/Moonlight.ps1')) } | ForEach-Object { $_.path.Substring(0, $_.path.Length - 'Moonlight.ps1'.Length) })
      $pre = $null
      $want = if ($tree.path) { $tree.path.TrimEnd('/') + '/app/' } else { '' }
      if ($want -and ($cands -contains $want)) { $pre = $want }
      elseif ($cands.Count -gt 0) { $pre = ($cands | Sort-Object { $_.Length } | Select-Object -First 1) }
      $items = @()
      if ($pre) {
        foreach ($f in $t.tree) {
          if ($f.type -ne 'blob' -or -not $f.path.StartsWith($pre)) { continue }
          $rel = $f.path.Substring($pre.Length)
          $enc = (($f.path -split '/') | ForEach-Object { [Uri]::EscapeDataString($_) }) -join '/'
          $items += @{ url = "https://raw.githubusercontent.com/$($tree.owner)/$($tree.repo)/$($tree.branch)/$enc"; path = (Join-Path (Join-Path $out 'app') $rel.Replace('/', '\')) }
        }
      }
      if ($items.Count -eq 0) { throw "Aucun dossier « app » (avec Moonlight.ps1) trouvé dans $($tree.owner)/$($tree.repo) (branche $($tree.branch)) sur GitHub. Vérifie que le dépôt est public et que les fichiers y sont." }
      Get-Many $items 'mise à jour'
    }
    $ps1 = Get-ChildItem $out -Recurse -Filter 'Moonlight.ps1' | Where-Object { $_.Directory.Name -eq 'app' } | Select-Object -First 1
    if (-not $ps1) { throw "La mise à jour ne contient pas de dossier app de Moonlight." }
    $src = $ps1.Directory.FullName
    foreach ($it in Get-ChildItem $src -Force) {
      if ($it.Name -in @('update-url.txt', 'curseforge.key')) { continue }
      try { Copy-Item -LiteralPath $it.FullName -Destination $app -Recurse -Force }
      catch { throw "Impossible d'écrire dans $app (Moonlight est peut-être dans « Program Files »). Relance Moonlight en administrateur, ou télécharge la mise à jour à la main. ($($_.Exception.Message))" }
    }
    # le numero annonce par update.json devient la version installee (evite de reproposer la meme mise a jour)
    if ($S.updateVer) { [IO.File]::WriteAllText((Join-Path $app 'version.txt'), [string]$S.updateVer) }
    # Moonlight.exe est verrouille tant qu'il tourne : la nouvelle copie est deposee a cote puis echangee au redemarrage
    $exe = Get-ChildItem $out -Recurse -Filter 'Moonlight.exe' | Select-Object -First 1
    if ($exe) { try { Copy-Item -LiteralPath $exe.FullName -Destination (Join-Path (Split-Path $app) 'Moonlight.exe.new') -Force } catch {} }
    Log "Mise à jour $($S.updateVer) installée."
  } finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}
# Ferme Moonlight et le rouvre tout seul (sur la nouvelle version)
function Restart-App {
  $app = Split-Path $WEB; $base = Split-Path $app
  $exe = Join-Path $base 'Moonlight.exe'; $bat = Join-Path $base 'Lancer_Moonlight.bat'
  $pp = [int]$S.parentPid
  $wait = if ($pp -gt 0) { $pp } else { $PID }
  $target = if ($pp -gt 0 -and (Test-Path $exe)) { $exe } elseif (Test-Path $bat) { $bat } else { $exe }
  $sc = Join-Path $env:TEMP ('moonlight-restart-' + [guid]::NewGuid().ToString('N') + '.ps1')
  $code = @'
param($WaitPid, $Target, $New, $Exe)
try { Wait-Process -Id $WaitPid -Timeout 30 -ErrorAction SilentlyContinue } catch {}
Start-Sleep -Milliseconds 800
if (Test-Path -LiteralPath $New) { try { Move-Item -LiteralPath $New -Destination $Exe -Force } catch {} }
Start-Process -FilePath $Target -WorkingDirectory (Split-Path $Target)
Remove-Item -LiteralPath $MyInvocation.MyCommand.Path -Force -ErrorAction SilentlyContinue
'@
  [IO.File]::WriteAllText($sc, $code, (New-Object Text.UTF8Encoding($false)))
  $q = [char]34
  Start-Process powershell.exe -WindowStyle Hidden -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', ($q + $sc + $q), '-WaitPid', $wait, '-Target', ($q + $target + $q), '-New', ($q + $exe + '.new' + $q), '-Exe', ($q + $exe + $q))
  $S.quit = Get-Date
}
