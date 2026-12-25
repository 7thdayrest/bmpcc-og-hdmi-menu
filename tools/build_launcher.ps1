# Builds installer\windows\Install HDMI Menu.exe from installer\windows\launcher\Launcher.cs
# with the C# compiler that ships with Windows (.NET Framework 4). No downloads.
# The built .exe is committed, so tools/make_release.py stays reproducible; rebuild only when Launcher.cs changes.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
if (-not (Test-Path $csc)) { throw 'C# compiler (.NET Framework 4) not found' }
$src = Join-Path $root 'installer\windows\launcher'
$out = Join-Path $root 'installer\windows\Install HDMI Menu.exe'
& $csc /nologo /target:winexe /platform:anycpu /optimize+ /r:System.Windows.Forms.dll `
    "/win32manifest:$(Join-Path $src 'app.manifest')" "/out:$out" (Join-Path $src 'Launcher.cs')
if ($LASTEXITCODE -ne 0) { throw "csc failed ($LASTEXITCODE)" }
'{0}  {1}' -f (Get-FileHash $out -Algorithm SHA256).Hash.ToLower(), $out
