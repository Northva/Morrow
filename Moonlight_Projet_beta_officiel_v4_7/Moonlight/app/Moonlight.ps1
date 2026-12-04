# =============================================================
# Moonlight - point d'entrée
#   app\Moonlight.ps1   ce fichier : serveur local + fenêtre
#   app\lib\*.ps1       le moteur (chargé dans l'ordre 01, 02, 03...)
#   app\web\            l'interface (HTML / CSS / JS)
# =============================================================
param([int]$LocalPort = 0, [switch]$NoBrowser, [int]$ParentPid = 0)   # Moonlight.exe passe -LocalPort et -NoBrowser (la fenetre est la sienne) et -ParentPid
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
try {
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

  $APP = $PSScriptRoot
  $LIB = Join-Path $APP 'lib'
  $WEB = Join-Path $APP 'web'
  if (-not (Test-Path (Join-Path $WEB 'index.html'))) { throw "Dossier 'web' introuvable : $WEB" }

  # Donnees de l'utilisateur (inchangé : tes instances et ton Java restent là)
  $ROOT = Join-Path $env:APPDATA '.moonlight'
  New-Item -ItemType Directory $ROOT -Force | Out-Null

  # Moteur = tous les fichiers lib\*.ps1 lus en UTF-8 puis assemblés dans l'ordre du nom
  $libFiles = @(Get-ChildItem $LIB -Filter '*.ps1' | Sort-Object Name)
  if ($libFiles.Count -eq 0) { throw "Aucun fichier dans $LIB" }
  $lib = ($libFiles | ForEach-Object { [IO.File]::ReadAllText($_.FullName, [Text.Encoding]::UTF8) }) -join "`n"

  $S = [hashtable]::Synchronized(@{
    log = [Collections.ArrayList]::Synchronized((New-Object Collections.ArrayList))
    account = $null; manifest = $null; ping = (Get-Date); pinged = $false; started = (Get-Date); bye = $null; parentPid = $ParentPid; quit = $null; servers = [hashtable]::Synchronized(@{})
  })

  # Serveur local (127.0.0.1 uniquement)
  $listener = $null; $port = 0
  $ports = if ($LocalPort -gt 0) { @($LocalPort) } else { 47831..47845 }
  foreach ($p in $ports) {
    try {
      $l = New-Object Net.HttpListener; $l.Prefixes.Add("http://127.0.0.1:$p/"); $l.Start()
      $listener = $l; $port = $p; break
    } catch {}
  }
  if (-not $listener) { throw 'Impossible de démarrer le serveur local de Moonlight.' }

  # Pool de threads : chaque requete (telechargement, lancement...) tourne sans bloquer les autres
  $iss = [Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
  foreach ($kv in @{ S = $S; ROOT = $ROOT; WEB = $WEB }.GetEnumerator()) {
    $iss.Variables.Add((New-Object Management.Automation.Runspaces.SessionStateVariableEntry($kv.Key, $kv.Value, $null)))
  }
  $pool = [runspacefactory]::CreateRunspacePool(1, 8, $iss, $Host); $pool.Open()
  $run = $lib + "`nHandle-Request `$args[0]"

  # Fenetre de l'application : Edge (present dans Windows 10/11) en mode application
  $url = "http://127.0.0.1:$port/"
  $profileDir = Join-Path $env:LOCALAPPDATA 'Moonlight\edge-profile'
  if (-not $NoBrowser) {
  try {
    Start-Process msedge.exe -ArgumentList "--app=$url", "--user-data-dir=`"$profileDir`"", '--start-maximized', '--no-first-run', '--disable-background-timer-throttling', '--disable-renderer-backgrounding', '--disable-backgrounding-occluded-windows'
  } catch { Start-Process $url }
  }

  $task = $listener.GetContextAsync()
  while ($listener.IsListening) {
    if ($task.Wait(1000)) {
      $ctx = $task.Result; $task = $listener.GetContextAsync()
      $ps = [powershell]::Create(); $ps.RunspacePool = $pool
      [void]$ps.AddScript($run).AddArgument($ctx); [void]$ps.BeginInvoke()
    }
    $now = Get-Date
    # redemarrage demande par la mise a jour : on laisse 1,5 s a la reponse pour partir, puis on s'arrete
    if ($S.quit -and (($now - $S.quit).TotalSeconds -gt 1.5)) { break }
    # La fenetre envoie un signal toutes les 2 s ; sans signal pendant 3 min (ou fenetre fermee), Moonlight se ferme
    if ($NoBrowser) {
      # Moonlight.exe garde la fenetre : on s'arrete seulement s'il disparait
      if ($ParentPid -gt 0 -and -not (Get-Process -Id $ParentPid -ErrorAction SilentlyContinue)) { break }
    } else {
      if ($S.pinged -and (($now - $S.ping).TotalSeconds -gt 180)) { break }
      # fenetre fermee (et pas simplement rechargee) : pas de signal depuis l'annonce de fermeture
      if ($S.bye -and ($S.ping -le $S.bye) -and (($now - $S.bye).TotalSeconds -gt 8)) { break }
      if (-not $S.pinged -and (($now - $S.started).TotalSeconds -gt 90)) { break }
    }
  }
  $listener.Stop(); $pool.Close()
} catch {
  [void][Windows.Forms.MessageBox]::Show("Moonlight n'a pas pu démarrer :`n" + $_.Exception.Message, 'Moonlight')
}
