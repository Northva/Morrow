# =============================================================
# Core
# Réglages communs et petites fonctions utilitaires
# =============================================================

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 -bor ([Net.SecurityProtocolType]12288) } catch {}
[Net.ServicePointManager]::DefaultConnectionLimit = 64
[Net.ServicePointManager]::Expect100Continue = $false
try { [Net.WebRequest]::DefaultWebProxy.Credentials = [Net.CredentialCache]::DefaultCredentials } catch {}
Add-Type -AssemblyName System.IO.Compression.FileSystem

function Log($m) { [void]$S.log.Add([string]$m) }
function Set-Prop($o, $n, $v) { if ($o.PSObject.Properties[$n]) { $o.$n = $v } else { Add-Member -InputObject $o -NotePropertyName $n -NotePropertyValue $v } }
function Nn($x) { @($x | Where-Object { $null -ne $_ }) }
function Need-File($path, $size) {
  if (-not (Test-Path $path)) { return $true }
  if ($size -and ((Get-Item $path).Length -ne [int64]$size)) { return $true }
  $false
}
function Out-Json($x) {
  if ($x -is [System.Array]) { if ($x.Count -eq 0) { return '[]' } }
  ConvertTo-Json -InputObject $x -Depth 8 -Compress
}
