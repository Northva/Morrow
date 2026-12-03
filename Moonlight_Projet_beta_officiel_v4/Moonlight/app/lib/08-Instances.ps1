# =============================================================
# Instances
# Lecture / écriture de la liste des instances
# =============================================================

# ---------- Instances ----------
function Read-Inst {
  $f = Join-Path $ROOT 'instances.json'
  if (-not (Test-Path $f)) { return @() }
  try { $j = [IO.File]::ReadAllText($f, [Text.Encoding]::UTF8) | ConvertFrom-Json } catch { return @() }
  if ($null -eq $j) { return @() }
  # ancien format {"value":[...],"Count":N} (bug de ConvertTo-Json dans PowerShell 5.1)
  if ($j.PSObject.Properties['value'] -and $j.PSObject.Properties['Count']) { $j = $j.value }
  return @($j | Where-Object { $_ -and $_.id })
}
function Write-Inst($l) {
  $parts = @(@($l) | Where-Object { $_ } | ForEach-Object { ConvertTo-Json -InputObject $_ -Depth 4 -Compress })
  $json = '[' + ($parts -join ',') + ']'
  [IO.File]::WriteAllText((Join-Path $ROOT 'instances.json'), $json, (New-Object Text.UTF8Encoding($false)))
}
function Add-Inst($name, $version, $loader, $vtype) {
  $l = @(Read-Inst); $id = [guid]::NewGuid().ToString('N').Substring(0, 10)
  $lo = if ($loader) { [string]$loader } else { 'vanilla' }; $vt = if ($vtype) { [string]$vtype } else { 'release' }
  $inst = [pscustomobject]@{ id = $id; name = [string]$name; version = [string]$version; loader = $lo; vtype = $vt }
  New-Item -ItemType Directory (Join-Path $ROOT "instances\$id") -Force | Out-Null
  Write-Inst ($l + $inst); $inst
}
