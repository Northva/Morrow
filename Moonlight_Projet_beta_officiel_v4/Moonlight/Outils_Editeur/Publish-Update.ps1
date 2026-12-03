# =============================================================
# Moonlight - Publication d'une mise a jour (outil pour TOI, l'editeur)
# Ne fait PAS partie de l'application distribuee aux joueurs.
#
# Ce que fait ce programme :
#   1. te demande le numero de version et les notes
#   2. met a jour app\version.txt et app\update-url.txt
#   3. compile Moonlight et cree Moonlight-<version>.zip
#   4. publie : GitHub (release + update.json) OU dossier a envoyer toi-meme
# Tous les Moonlight deja installes verront alors la mise a jour.
# =============================================================
param([string]$Version = '', [string]$Notes = '', [switch]$Obligatoire)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Root = Split-Path $PSScriptRoot
$AppDir = Join-Path $Root 'app'
$Dist = Join-Path $Root 'dist'
$CfgDir = Join-Path $env:APPDATA '.moonlight-publisher'
$CfgFile = Join-Path $CfgDir 'config.json'
New-Item -ItemType Directory $CfgDir -Force | Out-Null

function Say($t, $c = 'Gray') { Write-Host $t -ForegroundColor $c }
function Ask($q, $def = '') {
  $s = if ($def) { "$q [$def] : " } else { "$q : " }
  $a = Read-Host $s; if (-not $a) { $a = $def }; $a.Trim()
}
function Write-Utf8($path, $text) { [IO.File]::WriteAllText($path, $text, (New-Object Text.UTF8Encoding($false))) }

# ---------- Configuration (gardee entre deux publications) ----------
$cfg = @{ mode = ''; repo = ''; branch = 'main'; token = ''; base = '' }
if (Test-Path $CfgFile) {
  try { $o = Get-Content $CfgFile -Raw | ConvertFrom-Json; foreach ($p in $o.PSObject.Properties) { $cfg[$p.Name] = $p.Value } } catch {}
}
function Save-Cfg { Write-Utf8 $CfgFile (ConvertTo-Json -InputObject $cfg -Compress) }
function Get-Token { if ($cfg.token) { $sec = ConvertTo-SecureString $cfg.token; [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)) } else { '' } }

if (-not $cfg.mode) {
  Say ''
  Say 'Premiere utilisation : ou veux-tu heberger tes mises a jour ?' 'Cyan'
  Say '  1 = GitHub (gratuit, automatique : release + update.json envoyes pour toi)'
  Say '  2 = Mon propre site / serveur (je prepare les fichiers, tu les envoies)'
  $m = Ask 'Choix' '1'
  if ($m -eq '2') {
    $cfg.mode = 'dossier'
    $cfg.base = (Ask "Adresse https du dossier ou tu mettras les fichiers (ex. https://monsite.fr/moonlight)").TrimEnd('/')
    if ($cfg.base -notmatch '^https://') { throw "L'adresse doit commencer par https://" }
  } else {
    $cfg.mode = 'github'
    Say ''
    Say "Il te faut un depot GitHub PUBLIC (sinon les joueurs ne peuvent pas lire update.json)" 'Yellow'
    Say "et un jeton : github.com > Settings > Developer settings > Personal access tokens"
    Say "(Fine-grained, acces a ce depot, permission 'Contents' = Read and write)." 
    $cfg.repo = Ask 'Depot (format COMPTE/DEPOT, ex. Jean/Moonlight)'
    if ($cfg.repo -notmatch '^[\w.-]+/[\w.-]+$') { throw 'Format attendu : COMPTE/DEPOT' }
    $cfg.branch = Ask 'Branche' 'main'
    $sec = Read-Host 'Jeton GitHub (il ne s''affiche pas)' -AsSecureString
    $cfg.token = ConvertFrom-SecureString $sec   # chiffre pour TON compte Windows
  }
  Save-Cfg
  Say "Configuration enregistree. Pour la changer, supprime : $CfgFile" 'DarkGray'
}

# ---------- Version ----------
$verFile = Join-Path $AppDir 'version.txt'
$curVer = if (Test-Path $verFile) { (Get-Content $verFile -Raw).Trim() } else { '0.0' }
Say ''
Say "Version actuelle : $curVer" 'Cyan'
if (-not $Version) { $Version = Ask 'Nouvelle version (ex. 2.1)' }
try { if ([version]$Version -le [version]$curVer) { Say "Attention : $Version n'est pas plus recente que $curVer. Les joueurs ne verront rien." 'Yellow'; if ((Ask 'Continuer quand meme ? (o/N)' 'N') -notmatch '^[oOyY]') { return } } }
catch { throw "Version invalide : $Version (utilise un format comme 2.1 ou 2.1.0)" }
if (-not $Notes) { $Notes = Ask 'Notes de mise a jour (une phrase)' }
if (-not $Obligatoire) { $Obligatoire = ((Ask 'Mise a jour OBLIGATOIRE pour tous les joueurs ? (o/N)' 'N') -match '^[oOyY]') }

# ---------- Adresse de update.json ----------
if ($cfg.mode -eq 'github') {
  $updateJsonUrl = "https://raw.githubusercontent.com/$($cfg.repo)/$($cfg.branch)/update.json"
} else {
  $updateJsonUrl = "$($cfg.base)/update.json"
}

# ---------- minVersion : on garde l'ancienne sauf si obligatoire ----------
$minVersion = '0.0'
try { $old = (New-Object Net.WebClient).DownloadString($updateJsonUrl + '?t=' + [DateTime]::UtcNow.Ticks) | ConvertFrom-Json; if ($old.minVersion) { $minVersion = [string]$old.minVersion } } catch {}
if ($Obligatoire) { $minVersion = $Version }

# ---------- Fichiers de l'application ----------
Write-Utf8 $verFile $Version
Write-Utf8 (Join-Path $AppDir 'update-url.txt') $updateJsonUrl
Say ''
Say 'Compilation de Moonlight...' 'Cyan'
& cmd.exe /c "`"$(Join-Path $Root 'Build.bat')`" /silent"
if ($LASTEXITCODE -ne 0 -or -not (Test-Path (Join-Path $Dist 'Moonlight\Moonlight.exe'))) { throw 'La compilation a echoue.' }

$zipName = "Moonlight-$Version.zip"
$zipPath = Join-Path $Dist $zipName
if (Test-Path $zipPath) { Remove-Item $zipPath -Force }
Compress-Archive -Path (Join-Path $Dist 'Moonlight') -DestinationPath $zipPath -Force
$sha = (Get-FileHash $zipPath -Algorithm SHA256).Hash.ToLower()
Say "Archive creee : $zipPath" 'Green'

# ---------- Publication ----------
function New-UpdateJson($zipUrl, $pageUrl) {
  $o = [ordered]@{ version = $Version; minVersion = $minVersion; url = $pageUrl; zip = $zipUrl; sha256 = $sha; notes = $Notes }
  ConvertTo-Json -InputObject $o
}

if ($cfg.mode -eq 'github') {
  $tok = Get-Token
  $h = @{ Authorization = "Bearer $tok"; 'User-Agent' = 'moonlight-publisher'; Accept = 'application/vnd.github+json' }
  $api = "https://api.github.com/repos/$($cfg.repo)"
  Say 'Creation de la release GitHub...' 'Cyan'
  $tag = "v$Version"
  $body = ConvertTo-Json -InputObject @{ tag_name = $tag; name = "Moonlight $Version"; body = $Notes; draft = $false; prerelease = $false }
  try { $rel = Invoke-RestMethod -Method Post -Uri "$api/releases" -Headers $h -Body $body -ContentType 'application/json; charset=utf-8' }
  catch { throw "GitHub a refuse la creation de la release (la version $Version existe deja ? jeton valide ?) : $($_.Exception.Message)" }
  Say "Envoi de $zipName (cela peut prendre un moment)..." 'Cyan'
  $upUrl = ($rel.upload_url -replace '\{.*$', '') + '?name=' + [Uri]::EscapeDataString($zipName)
  $asset = Invoke-RestMethod -Method Post -Uri $upUrl -Headers $h -InFile $zipPath -ContentType 'application/zip'
  $json = New-UpdateJson $asset.browser_download_url $rel.html_url
  Write-Utf8 (Join-Path $Dist 'update.json') $json

  Say 'Mise a jour de update.json dans le depot...' 'Cyan'
  $put = @{ message = "Moonlight $Version"; content = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($json)); branch = $cfg.branch }
  try { $ex = Invoke-RestMethod -Method Get -Uri "$api/contents/update.json?ref=$($cfg.branch)" -Headers $h; $put.sha = $ex.sha } catch {}
  Invoke-RestMethod -Method Put -Uri "$api/contents/update.json" -Headers $h -Body (ConvertTo-Json -InputObject $put) -ContentType 'application/json; charset=utf-8' | Out-Null
  Say ''
  Say "PUBLIE ! Moonlight $Version est disponible pour tous les launchers." 'Green'
  Say "  Release     : $($rel.html_url)"
  Say "  update.json : $updateJsonUrl"
} else {
  $pub = Join-Path $Dist 'publication'
  New-Item -ItemType Directory $pub -Force | Out-Null
  Copy-Item $zipPath $pub -Force
  Write-Utf8 (Join-Path $pub 'update.json') (New-UpdateJson "$($cfg.base)/$zipName" "$($cfg.base)/$zipName")
  Say ''
  Say 'PRET. Envoie ces 2 fichiers dans le dossier de ton site :' 'Green'
  Say "  $pub\$zipName"
  Say "  $pub\update.json   (celui-ci en dernier)"
  Say "Adresse attendue : $updateJsonUrl"
  Start-Process explorer.exe -ArgumentList ('"' + $pub + '"')
}
Say ''
Say 'IMPORTANT : les joueurs qui ont deja Moonlight ne verront la mise a jour que si leur version contient deja' 'Yellow'
Say "l'adresse $updateJsonUrl (ils peuvent aussi la coller dans Reglages > Mises a jour)." 'Yellow'
