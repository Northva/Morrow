# =============================================================
# Auth
# Connexion au compte Microsoft / Minecraft
#   1. Microsoft : code a saisir sur microsoft.com/link (flux "appareil")
#   2. Xbox Live -> XSTS -> Minecraft Services
# Le jeton de renouvellement est garde, chiffre pour ton compte Windows,
# dans %APPDATA%\.moonlight\account.dat : pas besoin de se reconnecter a chaque fois.
# =============================================================

# Deux modes :
#  - "live"  (par defaut) : identifiant public du lanceur Minecraft officiel, via login.live.com
#  - "entra" : ta propre application Azure approuvee par Mojang. Ecris son identifiant dans
#              %APPDATA%\.moonlight\msa-client-id.txt et Moonlight passe automatiquement dans ce mode.
$MSA_CLIENT_DEFAULT = '00000000402b5328'
$LIVE_SCOPE = 'service::user.auth.xboxlive.com::MBI_SSL'
$LIVE_DEVICE = 'https://login.live.com/oauth20_connect.srf'
$LIVE_TOKEN = 'https://login.live.com/oauth20_token.srf'
$MSA_BASE = 'https://login.microsoftonline.com/consumers/oauth2/v2.0'
$MSA_SCOPE = 'XboxLive.signin offline_access'

function Get-MsaClientId {
  $f = Join-Path $ROOT 'msa-client-id.txt'
  if (Test-Path $f) { $v = ([IO.File]::ReadAllText($f)).Trim(); if ($v) { return $v } }
  return $MSA_CLIENT_DEFAULT
}
function Get-MsaMode { if ((Get-MsaClientId) -eq $MSA_CLIENT_DEFAULT) { return 'live' } else { return 'entra' } }
function Get-MsaUrls {
  if ((Get-MsaMode) -eq 'live') { return @{ device = $LIVE_DEVICE; token = $LIVE_TOKEN; scope = $LIVE_SCOPE } }
  return @{ device = "$MSA_BASE/devicecode"; token = "$MSA_BASE/token"; scope = $MSA_SCOPE }
}

# ---------- Lecture des erreurs HTTP ----------
function Get-ErrBody($err) {
  $m = $null
  try { if ($err.ErrorDetails -and $err.ErrorDetails.Message) { $m = $err.ErrorDetails.Message } } catch {}
  if (-not $m) { try { $sr = New-Object IO.StreamReader($err.Exception.Response.GetResponseStream()); $m = $sr.ReadToEnd() } catch {} }
  if ($m) { try { return ($m | ConvertFrom-Json) } catch {} }
  return $null
}
function Get-HttpCode($err) { try { return [int]$err.Exception.Response.StatusCode } catch { return 0 } }
function Short-Msg($txt) { $m = ([string]$txt) -replace '\s+', ' '; $i = $m.IndexOf(' Trace ID'); if ($i -gt 0) { $m = $m.Substring(0, $i) }; return $m.Trim() }

# ---------- Jeton de renouvellement (chiffre avec le compte Windows) ----------
function Save-Refresh($rt) {
  $enc = ConvertTo-SecureString -String ([string]$rt) -AsPlainText -Force | ConvertFrom-SecureString
  Set-Content (Join-Path $ROOT 'account.dat') $enc -Encoding ASCII
}
function Read-Refresh {
  $f = Join-Path $ROOT 'account.dat'
  if (-not (Test-Path $f)) { return $null }
  try {
    $ss = ([IO.File]::ReadAllText($f)).Trim() | ConvertTo-SecureString
    return [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($ss))
  } catch { return $null }
}
function Forget-Refresh { Remove-Item (Join-Path $ROOT 'account.dat') -Force -ErrorAction SilentlyContinue }

# ---------- Microsoft -> Xbox -> Minecraft ----------
function Get-MinecraftAccount($msaToken) {
  Log 'Connexion à Xbox Live…'
  $hdr = @{ Accept = 'application/json' }
  $prefixes = if ((Get-MsaMode) -eq 'live') { @('t=', 'd=', '') } else { @('d=') }
  $xbl = $null
  foreach ($pre in $prefixes) {
    try {
      $xbl = Invoke-RestMethod -Method Post -Uri 'https://user.auth.xboxlive.com/user/authenticate' -ContentType 'application/json' -Headers $hdr -Body (@{ Properties = @{ AuthMethod = 'RPS'; SiteName = 'user.auth.xboxlive.com'; RpsTicket = ($pre + $msaToken) }; RelyingParty = 'http://auth.xboxlive.com'; TokenType = 'JWT' } | ConvertTo-Json -Depth 5 -Compress)
      break
    } catch { $xbl = $null }
  }
  if (-not $xbl) { throw 'Xbox Live a refusé la connexion. Réessaie dans un instant.' }

  try {
    $xsts = Invoke-RestMethod -Method Post -Uri 'https://xsts.auth.xboxlive.com/xsts/authorize' -ContentType 'application/json' -Headers $hdr -Body (@{ Properties = @{ SandboxId = 'RETAIL'; UserTokens = @($xbl.Token) }; RelyingParty = 'rp://api.minecraftservices.com/'; TokenType = 'JWT' } | ConvertTo-Json -Depth 5 -Compress)
  } catch {
    $b = Get-ErrBody $_
    $x = if ($b -and $b.XErr) { [string]$b.XErr } else { '' }
    $xerr = @{
      '2148916233' = "Ce compte Microsoft n'a pas de profil Xbox. Crée-en un sur xbox.com puis réessaie."
      '2148916235' = "Xbox Live n'est pas disponible dans ton pays."
      '2148916238' = "Compte enfant : ajoute-le à une famille Microsoft (account.microsoft.com/family) puis réessaie."
    }
    if ($x -and $xerr.ContainsKey($x)) { throw $xerr[$x] }
    throw 'Xbox Live (XSTS) a refusé la connexion.'
  }
  $uhs = $xsts.DisplayClaims.xui[0].uhs

  Log 'Connexion à Minecraft…'
  try {
    $mc = Invoke-RestMethod -Method Post -Uri 'https://api.minecraftservices.com/authentication/login_with_xbox' -ContentType 'application/json' -Body (@{ identityToken = "XBL3.0 x=$uhs;$($xsts.Token)" } | ConvertTo-Json -Compress)
  } catch {
    $c = Get-HttpCode $_
    if ($c -eq 403) { throw "Mojang a refusé cette application (identifiant client non autorisé). Voir le README, rubrique « Connexion »." }
    throw "Minecraft a refusé la connexion (code $c)."
  }

  try {
    $prof = Invoke-RestMethod -Uri 'https://api.minecraftservices.com/minecraft/profile' -Headers @{ Authorization = "Bearer $($mc.access_token)" }
  } catch {
    if ((Get-HttpCode $_) -eq 404) { throw 'Ce compte Microsoft ne possède pas Minecraft Java Edition.' }
    throw 'Impossible de lire le profil Minecraft.'
  }
  $life = [Math]::Max(120, [int]$mc.expires_in - 300)
  $S.account = @{ name = [string]$prof.name; uuid = [string]$prof.id; token = [string]$mc.access_token; type = 'msa'; expires = (Get-Date).AddSeconds($life) }
}

# ---------- Connexion (code a saisir sur microsoft.com/link) ----------
function Login-Microsoft {
  $cid = Get-MsaClientId; $u = Get-MsaUrls
  try {
    $form = @{ client_id = $cid; scope = $u.scope }
    if ((Get-MsaMode) -eq 'live') { $form.response_type = 'device_code' }
    $dc = Invoke-RestMethod -Method Post -Uri $u.device -Body $form
  } catch {
    $b = Get-ErrBody $_
    if ($b -and $b.error_description) { throw ('Microsoft : ' + (Short-Msg $b.error_description)) }
    if ($b -and $b.error) { throw ('Microsoft : ' + [string]$b.error) }
    throw 'Impossible de joindre Microsoft. Vérifie ta connexion Internet.'
  }
  $url = if ($dc.verification_uri_complete) { [string]$dc.verification_uri_complete } else { [string]$dc.verification_uri }
  Log ('CODE:' + $dc.user_code + '|' + $url)
  try { Start-Process $url } catch {}

  $interval = [Math]::Max(3, [int]$dc.interval)
  $end = (Get-Date).AddSeconds([int]$dc.expires_in)
  $t = $null
  while (-not $t -and (Get-Date) -lt $end) {
    Start-Sleep -Seconds $interval
    try {
      $t = Invoke-RestMethod -Method Post -Uri $u.token -Body @{ grant_type = 'urn:ietf:params:oauth:grant-type:device_code'; client_id = $cid; device_code = $dc.device_code }
    } catch {
      $b = Get-ErrBody $_
      $code = if ($b -and $b.error) { [string]$b.error } else { '' }
      if ($code -eq 'authorization_pending') { continue }
      if ($code -eq 'slow_down') { $interval += 5; continue }
      if ($code -eq 'authorization_declined') { throw 'Connexion refusée sur la page Microsoft.' }
      if ($code -eq 'expired_token') { throw 'Le code a expiré. Clique à nouveau sur « Se connecter ».' }
      if ($code) { throw ('Microsoft : ' + (Short-Msg $b.error_description)) }
    }
  }
  if (-not $t) { throw 'Connexion expirée. Réessaie.' }
  if ($t.refresh_token) { Save-Refresh $t.refresh_token }
  Get-MinecraftAccount $t.access_token
  return @{ name = $S.account.name }
}

# ---------- Reconnexion automatique ----------
function Refresh-Login($rt) {
  try {
    $u = Get-MsaUrls
    $t = Invoke-RestMethod -Method Post -Uri $u.token -Body @{ grant_type = 'refresh_token'; client_id = (Get-MsaClientId); refresh_token = $rt; scope = $u.scope }
  } catch {
    $b = Get-ErrBody $_
    if ($b -and $b.error -eq 'invalid_grant') { Forget-Refresh; throw 'Ta session a expiré. Clique sur « Se connecter ».' }
    throw 'Impossible de renouveler la connexion Microsoft.'
  }
  if ($t.refresh_token) { Save-Refresh $t.refresh_token }
  Get-MinecraftAccount $t.access_token
}
# Appelee au demarrage de l'interface : renvoie le pseudo si une session est gardee
function Restore-Session {
  $rt = Read-Refresh
  if (-not $rt) { return @{ name = $null } }
  try { Refresh-Login $rt; return @{ name = $S.account.name } } catch { return @{ name = $null } }
}
# Appelee avant de lancer le jeu
function Ensure-Login {
  $a = $S.account
  if ($a -and $a.type -eq 'msa' -and $a.token -and $a.expires -and ((Get-Date) -lt $a.expires)) { return }
  $rt = Read-Refresh
  if ($rt) { Log 'Renouvellement de la connexion…'; Refresh-Login $rt; return }
  throw 'Connecte-toi avec ton compte Microsoft possédant Minecraft Java acheté officiellement.'
}
function Logout-Microsoft { Forget-Refresh; $S.account = $null; return @{ ok = $true } }
