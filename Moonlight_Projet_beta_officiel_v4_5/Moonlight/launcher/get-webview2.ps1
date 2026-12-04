# Telecharge WebView2 (fenetre integree) depuis NuGet et copie les fichiers utiles dans -Dest
param([string]$Dest)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.IO.Compression.FileSystem
$tmp = Join-Path $env:TEMP ('wv2_' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $tmp -Force | Out-Null
try {
  $zip = Join-Path $tmp 'wv2.zip'
  (New-Object Net.WebClient).DownloadFile('https://www.nuget.org/api/v2/package/Microsoft.Web.WebView2', $zip)
  $x = Join-Path $tmp 'x'
  [IO.Compression.ZipFile]::ExtractToDirectory($zip, $x)
  New-Item -ItemType Directory $Dest -Force | Out-Null
  $lib = Join-Path $x 'lib\net462'
  Copy-Item (Join-Path $lib 'Microsoft.Web.WebView2.Core.dll') $Dest -Force
  Copy-Item (Join-Path $lib 'Microsoft.Web.WebView2.WinForms.dll') $Dest -Force
  foreach ($a in @(@('win-x64', 'x64'), @('win-x86', 'x86'))) {
    $src = Join-Path $x ('runtimes\' + $a[0] + '\native\WebView2Loader.dll')
    if (Test-Path $src) {
      foreach ($sub in @($a[1], ('runtimes\' + $a[0] + '\native'))) {
        $d = Join-Path $Dest $sub
        New-Item -ItemType Directory $d -Force | Out-Null
        Copy-Item $src $d -Force
      }
    }
  }
} finally {
  Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
