# BMPCC OG HDMI Menu - Windows installer.
# Started by "Install HDMI Menu.exe" or "Install HDMI Menu.bat" (both do the same). Shows a window with two choices:
#   Install HDMI menu                     -> flash the mod firmware
#   Revert camera to stock firmware 2.1   -> flash Blackmagic's stock firmware back
# For either choice it prepares Blackmagic Camera Setup 10.2 (patched updater + chosen firmware), opens it for the
# flash, and when Camera Setup is closed puts Camera Setup's own files back to stock, so it works normally again.
#
# Safety rules:
# - Every file is SHA-256 checked before and after it is copied.
# - Only known files are replaced (Camera Setup 10.2 stock or this installer's own). Anything else: stop.
# - An unknown data-bd73.bin (for example another community firmware) is kept in the backup folder, never lost.
# - Stock copies are kept in %ProgramData%\BMPCC HDMI Menu\stock. They are the way back.
# - The patched updater is made on this PC from the installed stock file. It is never downloaded.
#
# Test switches (not needed by users): -Action install|revert|restore -NoGui -NoLaunch -CamDir <dir> -DataDir <dir>
#   -Snapshot <png> [-SnapshotView idle|flash|done] (draw the window to a picture and close; no admin needed)
param(
    [ValidateSet('', 'install', 'revert', 'restore')][string]$Action = '',
    [switch]$NoGui,
    [switch]$NoLaunch,
    [string]$Snapshot = '',
    [ValidateSet('idle', 'flash', 'done')][string]$SnapshotView = 'idle',
    [string]$CamDir = 'C:\Program Files (x86)\Blackmagic Design\Blackmagic Camera Setup',
    [string]$DataDir = (Join-Path $env:ProgramData 'BMPCC HDMI Menu')
)
$ErrorActionPreference = 'Stop'
$Version = '1.1'

# ---------------------------------------------------------------- constants
$H = @{
    stockDll  = '73a3ea555395bc1cccee983a0dc0d964edfa4da4c50c32c2e58b992094ad69c8'  # Camera Setup 10.2
    patchDll  = 'e565dc88f42b33e34467176f9c3761d92a0ea6a85656a544a38847a108542be5'  # updater patch v3
    patchDll2 = '3f981c3bb1dc7de53faf566f33e3cfce7bd64a3e943b4a1ed0dde61a98231216'  # updater patch v2 (older)
    patchDll1 = 'c6f1248d307da13952a944e742c8a507ae9431b9bb4672fa7984e6694503ebfe'  # updater patch v1 (older)
    stockBin  = '652f9da909706cace1ca24b4eb14b7ce4504c2cabce5999ebc54ffc6dc7f162c'  # Pocket firmware 2.1
    modBin    = '4d09ee4b677aeec810e2fe95955ece68642f0e24bd093b3f2eb4f4c74446e85c'  # HDMI menu v1.0
}
function ConvertFrom-Hex([string]$s) { , [byte[]]($s -split '(..)' -ne '' | ForEach-Object { [Convert]::ToByte($_, 16) }) }
# Updater patch v3 (same as tools/patch_updater.py). Entries: file offset, stock bytes, patched bytes.
# 1. VisibleUSBCamera::firmwareUpdateAvailable answers "update available" -> Update is offered.
# 2. CameraFirmwareUpdate::onDeviceReady (after the flash): the jump to "Update Failed" is removed, so the end of a
#    flash takes Camera Setup's own success path. Real USB/write errors still show "Update Failed" (flash path).
$DllEdits = @(
    @(0x10EAE, (ConvertFrom-Hex '7507'), (ConvertFrom-Hex '9090')),
    @(0x15C0F, (ConvertFrom-Hex '751c'), (ConvertFrom-Hex '9090'))
)
# Updater patch v2 (never released): asked the camera right after the flash, which said "Update Failed" even after a
# good flash (the camera has not started yet). Recognised and undone, never made.
$DllEditsV2 = @(
    @(0x10EAE, (ConvertFrom-Hex '7507'), (ConvertFrom-Hex '9090')),
    @(0x15C03,
      (ConvertFrom-Hex ('488b4b20488b01ff505884c0751c488b4b20e8c6bcffff488b4b18ba020000004883c4205be993040000' +
                        '488b4b18ba030000004883c4205be980040000')),
      (ConvertFrom-Hex ('488b4b20488b49104885c9741a488b01ff504884c07410488b4b20e8bdbcffffba02000000eb05' +
                        'ba03000000488b4b184883c4205be983040000cccccc')))
)
# Updater patch v1 (v1.0 manual install): firmwareIsCurrent() returned false. Recognised and undone, never made.
$DllEditsV1 = @(
    , @(0x8460, [byte[]](0x40, 0x57, 0x48, 0x83, 0xEC, 0x20), [byte[]](0x31, 0xC0, 0xC3, 0x90, 0x90, 0x90))
)

$CamPlugins = Join-Path $CamDir 'AdminUtility\PlugIns\Cameras'
$DstDll     = Join-Path $CamPlugins 'LegacyCameraPlugin.dll'
$DstBin     = Join-Path $CamPlugins 'Resources\data-bd73.bin'
$CamExe     = Join-Path $CamDir 'BlackmagicCameraSetup.exe'
$StockDir   = Join-Path $DataDir 'stock'
$BakDll     = Join-Path $StockDir 'LegacyCameraPlugin.dll'
$BakBin     = Join-Path $StockDir 'data-bd73.bin'
$OtherDir   = Join-Path $DataDir 'other'
$LogFile    = Join-Path $DataDir 'installer.log'
$LastFile   = Join-Path $DataDir 'last-flash.txt'   # "install|revert yyyy-MM-dd", same format as the Mac installer

# ---------------------------------------------------------------- helpers
function Write-Log($m) {
    if (-not (Test-Path -LiteralPath $DataDir)) { New-Item -ItemType Directory -Force -Path $DataDir | Out-Null }
    $l = "$(Get-Date -Format s)  $m"
    Add-Content -LiteralPath $LogFile -Value $l -Encoding utf8
    if ($NoGui) { Write-Host $l }
}
function Get-Sha($p) {
    if (-not (Test-Path -LiteralPath $p)) { return 'missing' }
    (Get-FileHash -Algorithm SHA256 -LiteralPath $p).Hash.ToLower()
}
function Get-BytesSha([byte[]]$b) {
    $s = [System.Security.Cryptography.SHA256]::Create()
    try { ([BitConverter]::ToString($s.ComputeHash($b)) -replace '-', '').ToLower() } finally { $s.Dispose() }
}
function Assert-Sha($p, $want, $what) {
    $got = Get-Sha $p
    if ($got -ne $want) { throw "$what check failed: $p has hash $got, expected $want." }
    Write-Log "ok  $what  $($got.Substring(0,16))...  $p"
}

function Find-ModFirmware {
    foreach ($p in @((Join-Path $PSScriptRoot 'bd73_21_HDMIMENU.bin'),
                     (Join-Path $PSScriptRoot '..\..\..\firmware\bd73_21_HDMIMENU.bin'))) {
        if (Test-Path -LiteralPath $p) {
            if ((Get-Sha $p) -ne $H.modBin) { throw "The HDMI menu firmware file is damaged ($p). Download the installer again." }
            return (Resolve-Path -LiteralPath $p).Path
        }
    }
    throw "The HDMI menu firmware file (bd73_21_HDMIMENU.bin) was not found next to the installer. Unzip the whole download first, then run 'Install HDMI Menu' from the unzipped folder."
}

function Get-CamSetupProcess {
    $root = (Resolve-Path -LiteralPath $CamDir).Path.TrimEnd('\') + '\'
    @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith($root, [StringComparison]::OrdinalIgnoreCase) })
}

# What is installed right now.
function Get-State {
    $dll = Get-Sha $DstDll; $bin = Get-Sha $DstBin
    [pscustomobject]@{
        Dll = $(switch ($dll) { $H.stockDll { 'stock' } $H.patchDll { 'patched' } $H.patchDll2 { 'patched' } $H.patchDll1 { 'patched' } 'missing' { 'missing' } default { 'unknown' } })
        Bin = $(switch ($bin) { $H.stockBin { 'stock' } $H.modBin { 'mod' } 'missing' { 'missing' } default { 'unknown' } })
        BinHash = $bin
        HaveStockBin = ((Get-Sha $BakBin) -eq $H.stockBin) -or ($bin -eq $H.stockBin)
    }
}

function Assert-CameraSetupReady {
    if (-not (Test-Path -LiteralPath $DstDll)) {
        throw "Blackmagic Camera Setup 10.2 was not found on this PC. Install it from Blackmagic's support page (it shows in Windows as 'Blackmagic Camera Utility 10.2'), then run this again."
    }
    $st = Get-State
    if ($st.Dll -eq 'unknown') {
        throw "This installer works with Blackmagic Camera Setup 10.2 only, and a different version is installed. Install Camera Setup 10.2 from Blackmagic's support page, then run this again. Nothing was changed."
    }
    if ($st.Bin -eq 'missing') { throw "Camera Setup's Pocket firmware file is missing. Reinstall Blackmagic Camera Setup 10.2, then run this again." }
    $p = Get-CamSetupProcess
    if ($p.Count) { throw "Please close Blackmagic Camera Setup first, then try again." }
}

# Keep stock copies of both files. Taken from the installed files while they are stock.
function Save-StockCopies {
    New-Item -ItemType Directory -Force -Path $StockDir | Out-Null
    if ((Get-Sha $BakDll) -ne $H.stockDll -and (Get-Sha $DstDll) -eq $H.stockDll) {
        Copy-Item -LiteralPath $DstDll -Destination $BakDll -Force; Assert-Sha $BakDll $H.stockDll 'stock updater backup'
    }
    if ((Get-Sha $BakBin) -ne $H.stockBin -and (Get-Sha $DstBin) -eq $H.stockBin) {
        Copy-Item -LiteralPath $DstBin -Destination $BakBin -Force; Assert-Sha $BakBin $H.stockBin 'stock firmware backup'
    }
}

# Write each edit's bytes (index 1 = stock, 2 = patched) into $b. With $expect, first check the bytes there.
# $b is left untyped on purpose: a [byte[]] parameter would make a copy of an object[] and the edits would be lost.
function Set-DllEdits($b, $edits, [int]$to, [int]$expect = 0) {
    foreach ($e in $edits) {
        $off = $e[0]
        if ($expect) {
            $want = $e[$expect]
            for ($i = 0; $i -lt $want.Length; $i++) {
                if ($b[$off + $i] -ne $want[$i]) { throw "Unexpected updater file contents. Nothing was changed." }
            }
        }
        $new = $e[$to]
        for ($i = 0; $i -lt $new.Length; $i++) { $b[$off + $i] = $new[$i] }
    }
}

# Stock updater bytes: from the backup, the installed stock file, or by undoing a known patch (v3, v2 or v1).
function Get-StockDllBytes {
    foreach ($p in @($BakDll, $DstDll)) {
        if ((Get-Sha $p) -eq $H.stockDll) { return [IO.File]::ReadAllBytes($p) }
    }
    $cur = Get-Sha $DstDll
    # Plain assignments: "$undo = if ..." would unroll the one-entry v1 list.
    $undo = $null
    if ($cur -eq $H.patchDll) { $undo = $DllEdits }
    if ($cur -eq $H.patchDll2) { $undo = $DllEditsV2 }
    if ($cur -eq $H.patchDll1) { $undo = $DllEditsV1 }
    if ($undo) {
        $b = [IO.File]::ReadAllBytes($DstDll)
        Set-DllEdits $b $undo 1
        if ((Get-BytesSha $b) -eq $H.stockDll) { return $b }
    }
    throw "The stock Camera Setup updater file was not found. Reinstall Blackmagic Camera Setup 10.2, then run this again."
}

function Get-StockBinPath {
    foreach ($p in @($BakBin, $DstBin)) { if ((Get-Sha $p) -eq $H.stockBin) { return $p } }
    throw "The stock Pocket firmware 2.1 file was not found on this PC. Reinstall Blackmagic Camera Setup 10.2 (it puts the stock file back), then run this again."
}

function Write-FileChecked([byte[]]$bytes, $dst, $want, $what) {
    if ((Get-BytesSha $bytes) -ne $want) { throw "${what}: prepared bytes have the wrong hash. Nothing was written." }
    [IO.File]::WriteAllBytes($dst, $bytes)
    Assert-Sha $dst $want $what
}

function Copy-FileChecked($src, $dst, $want, $what) {
    if ((Get-Sha $src) -ne $want) { throw "${what}: source file $src has the wrong hash. Nothing was written." }
    $tmp = "$dst.hdmimenu-tmp"
    Copy-Item -LiteralPath $src -Destination $tmp -Force
    Assert-Sha $tmp $want "$what (copy)"
    Move-Item -LiteralPath $tmp -Destination $dst -Force
    Assert-Sha $dst $want $what
}

# Keep an unknown data-bd73.bin (e.g. another community firmware) before replacing it.
function Save-UnknownBin {
    # (PowerShell names ignore case: never call a local $h, it would hide the $H table.)
    $cur = Get-Sha $DstBin
    if (@($H.stockBin, $H.modBin, 'missing') -contains $cur) { return }
    New-Item -ItemType Directory -Force -Path $OtherDir | Out-Null
    $keep = Join-Path $OtherDir ("data-bd73-" + $cur.Substring(0, 8) + ".bin")
    if (-not (Test-Path -LiteralPath $keep)) { Copy-Item -LiteralPath $DstBin -Destination $keep; Assert-Sha $keep $cur 'kept unknown firmware' }
    Write-Log "kept unknown data-bd73.bin ($cur) as $keep"
}

# install | revert: patched updater + chosen firmware into Camera Setup.
function Invoke-Prepare($what) {
    Write-Log "==== PREPARE $what (installer $Version)"
    Assert-CameraSetupReady
    $fw = if ($what -eq 'install') { Find-ModFirmware } else { $null }
    Save-StockCopies
    $stockBin = Get-StockBinPath      # needed for both: install restores it after the flash
    $dll = Get-StockDllBytes
    Set-DllEdits $dll $DllEdits 2 1
    Save-UnknownBin
    Write-FileChecked $dll $DstDll $H.patchDll 'patched updater'
    if ($what -eq 'install') { Copy-FileChecked $fw $DstBin $H.modBin 'HDMI menu firmware' }
    else { Copy-FileChecked $stockBin $DstBin $H.stockBin 'stock firmware 2.1' }
    Write-Log "PREPARED $what"
}

# Put Camera Setup's own files back to stock.
function Invoke-Restore {
    Write-Log '==== RESTORE Camera Setup'
    if (-not (Test-Path -LiteralPath $DstDll)) { throw "Blackmagic Camera Setup was not found on this PC." }
    if ((Get-CamSetupProcess).Count) { throw "Please close Blackmagic Camera Setup first, then try again." }
    $st = Get-State
    if ($st.Dll -eq 'unknown') { throw "The installed Camera Setup is not version 10.2. Nothing was changed." }
    Save-StockCopies
    $dll = Get-StockDllBytes
    $bin = Get-StockBinPath
    if ($st.Dll -ne 'stock') { Write-FileChecked $dll $DstDll $H.stockDll 'stock updater' }
    if ($st.Bin -ne 'stock') { Save-UnknownBin; Copy-FileChecked $bin $DstBin $H.stockBin 'stock firmware 2.1' }
    Write-Log 'RESTORED'
}

function Start-CameraSetup {
    if ($NoLaunch) { Write-Log 'NoLaunch: Camera Setup not started'; return }
    # Through Explorer, so Camera Setup runs as the normal user, not as administrator.
    Start-Process -FilePath "$env:WINDIR\explorer.exe" -ArgumentList "`"$CamExe`""
    Write-Log 'Camera Setup started'
}

# What this PC last flashed (it cannot see the camera itself, so this is only a record of this installer's runs).
function Save-LastFlash($what) {
    try { Set-Content -LiteralPath $LastFile -Value ('{0} {1}' -f $what, (Get-Date -Format 'yyyy-MM-dd')) -Encoding ASCII; Write-Log "last flash: $what" }
    catch { Write-Log "could not save last flash: $($_.Exception.Message)" }
}
function Get-LastFlashText {
    try {
        if (-not (Test-Path -LiteralPath $LastFile)) { return 'None yet' }
        $w, $d = ((Get-Content -LiteralPath $LastFile -TotalCount 1) -split ' ', 2)
        $name = switch ($w) { 'install' { 'HDMI menu' } 'revert' { 'Stock firmware 2.1' } default { return 'None yet' } }
        $date = [datetime]::ParseExact($d.Trim(), 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
        "$name, " + $date.ToString('d MMM yyyy', [Globalization.CultureInfo]::InvariantCulture)
    } catch { 'None yet' }
}

# ---------------------------------------------------------------- command-line mode (tests)
if ($NoGui) {
    try {
        switch ($Action) {
            'install' { Invoke-Prepare 'install'; Start-CameraSetup }
            'revert'  { Invoke-Prepare 'revert';  Start-CameraSetup }
            'restore' { Invoke-Restore }
            default   { $s = Get-State; Write-Host "updater: $($s.Dll)  firmware: $($s.Bin)  stock 2.1 available: $($s.HaveStockBin)" }
        }
        exit 0
    } catch { Write-Log "FAILED: $($_.Exception.Message)"; Write-Host "FAILED: $($_.Exception.Message)"; exit 1 }
}

# ---------------------------------------------------------------- run as administrator
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin -and -not $Snapshot) {
    try {
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$PSCommandPath`"")
    } catch {
        Add-Type -AssemblyName System.Windows.Forms
        [void][System.Windows.Forms.MessageBox]::Show("The installer needs administrator permission to change Blackmagic Camera Setup's files. Run it again and click Yes when Windows asks.", 'BMPCC OG HDMI Menu', 'OK', 'Warning')
    }
    exit
}

# ---------------------------------------------------------------- window
# Look: square label strips, the way a camera assistant labels gear (direction contract in
# .impeccable/surfaces/). Labels are plain rectangles; every control is a normal Windows button.
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
# Draw at the screen's real scale (125%, 150%...) instead of letting Windows stretch a 100% picture, which blurs text.
# Must run before any window exists; the layout below already scales by $Px.
try {
    Add-Type -TypeDefinition 'using System.Runtime.InteropServices; public static class HdmiMenuDpi { [DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); }'
    [void][HdmiMenuDpi]::SetProcessDPIAware()
} catch { }
[System.Windows.Forms.Application]::EnableVisualStyles()

function New-Rgb([int]$v) { [System.Drawing.Color]::FromArgb(255, ($v -shr 16) -band 255, ($v -shr 8) -band 255, $v -band 255) }
$Col = @{
    Lid = New-Rgb 0x1E2024; LidText = New-Rgb 0xB9B7B0; Ground = New-Rgb 0xECEBE6; Case = New-Rgb 0xFFFFFF
    Line = New-Rgb 0xD6D4CC; Tape = New-Rgb 0xF4F2EA; Ink = New-Rgb 0x1E2024; Muted = New-Rgb 0x5F5E58
    Yellow = New-Rgb 0xF2C230; YellowHover = New-Rgb 0xE6B41E; YellowDown = New-Rgb 0xD4A412; Off = New-Rgb 0xDAD8D0
    Dash = New-Rgb 0xA9A79F; Green = New-Rgb 0x2F7A4C; Red = New-Rgb 0xB8392E
    BtnHover = New-Rgb 0xF4F3EF; BtnDown = New-Rgb 0xE6E4DD; BtnLine = New-Rgb 0x9C9A92
}
$NoticeEdge = @{ warn = $Col.Ink; ok = $Col.Green; bad = $Col.Red }

function New-UiFont($family, [float]$size, $style = 'Regular', $fallback = 'Segoe UI Semibold') {
    $f = New-Object System.Drawing.Font($family, $size, [System.Drawing.FontStyle]$style)
    if ($f.Name -ne $family) { $f.Dispose(); $f = New-Object System.Drawing.Font($fallback, $size, [System.Drawing.FontStyle]$style) }
    $f
}
$Fnt = @{
    Body     = New-UiFont 'Segoe UI' 10
    Small    = New-UiFont 'Segoe UI' 9
    Semi     = New-UiFont 'Segoe UI Semibold' 10
    TapeBig  = New-UiFont 'Bahnschrift SemiBold Condensed' 17
    Tape     = New-UiFont 'Bahnschrift SemiBold Condensed' 10.5
    StepName = New-UiFont 'Bahnschrift SemiBold Condensed' 11
    Primary  = New-UiFont 'Bahnschrift SemiBold' 13
}

# Layout is written in 96-dpi pixels and scaled here; fonts are in points and scale by themselves.
$g0 = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero); $Px = $g0.DpiX / 96; $g0.Dispose()
function Get-Px([double]$v) { [int][Math]::Round($v * $Px) }
$WinW = 620; $Pad = 28; $Inner = $WinW - 2 * $Pad

function Set-DoubleBuffer($c) {
    [System.Windows.Forms.Control].GetProperty('DoubleBuffered', [Reflection.BindingFlags]'NonPublic,Instance').SetValue($c, $true, $null)
}
# Height a label needs for its text at this width. Asks the label itself: TextRenderer.MeasureText
# with other flags came out about one line short, which cut off the last line of the done text.
function Measure-LabelHeight($label, [int]$width) {
    $label.GetPreferredSize((New-Object System.Drawing.Size($width, 0))).Height
}

# ---- drawing
function Initialize-Graphics($g) {
    $g.SmoothingMode = 'AntiAlias'
    $g.TextRenderingHint = 'AntiAliasGridFit'
}
# Draws one label strip; returns its size. $w = 0 sizes the strip to its text.
function Draw-Label($g, [string]$text, $font, [float]$x, [float]$y, $fill, $ink, [float]$w = 0) {
    $sf = [System.Drawing.StringFormat]::GenericTypographic
    $sz = $g.MeasureString($text, $font, 2000, $sf)
    $padX = 10 * $Px; $padY = 4 * $Px
    if ($w -le 0) { $w = $sz.Width + 2 * $padX }
    $ht = $sz.Height + 2 * $padY
    $b = New-Object System.Drawing.SolidBrush($fill); $g.FillRectangle($b, $x, $y, $w, $ht)
    $tb = New-Object System.Drawing.SolidBrush($ink); $g.DrawString($text, $font, $tb, ($x + $padX), ($y + $padY), $sf)
    $b.Dispose(); $tb.Dispose()
    New-Object System.Drawing.SizeF($w, $ht)
}
function Draw-Tick($g, $color, [float]$x, [float]$y, [float]$s) {
    $pen = New-Object System.Drawing.Pen($color, [float](2.2 * $Px))
    $pen.StartCap = 'Round'; $pen.EndCap = 'Round'; $pen.LineJoin = 'Round'
    $g.DrawLines($pen, [System.Drawing.PointF[]]@(
        (New-Object System.Drawing.PointF($x, ($y + $s * 0.55))),
        (New-Object System.Drawing.PointF(($x + $s * 0.38), ($y + $s * 0.9))),
        (New-Object System.Drawing.PointF(($x + $s), ($y + $s * 0.1)))))
    $pen.Dispose()
}
function New-RoundRect([float]$x, [float]$y, [float]$w, [float]$ht, [float]$r) {
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = 2 * $r
    $p.AddArc($x, $y, $d, $d, 180, 90); $p.AddArc(($x + $w - $d), $y, $d, $d, 270, 90)
    $p.AddArc(($x + $w - $d), ($y + $ht - $d), $d, $d, 0, 90); $p.AddArc($x, ($y + $ht - $d), $d, $d, 90, 90)
    $p.CloseFigure(); $p
}
function Draw-CaseFrame($g, $ctl, $edge) {
    $path = New-RoundRect 0.5 0.5 ($ctl.Width - 1.5) ($ctl.Height - 1.5) (6 * $Px)
    $pen = New-Object System.Drawing.Pen($edge, [float]$Px); $g.DrawPath($pen, $path); $pen.Dispose(); $path.Dispose()
}

# ---- controls
$form = New-Object System.Windows.Forms.Form
$form.Text = 'BMPCC OG HDMI Menu'
$form.Font = $Fnt.Body
$form.AutoScaleMode = 'None'
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox = $false
$form.BackColor = $Col.Ground
$form.AutoScroll = $true
$iconBmp = New-Object System.Drawing.Bitmap(32, 32)
$ig = [System.Drawing.Graphics]::FromImage($iconBmp); $ig.SmoothingMode = 'AntiAlias'
$ip = New-RoundRect 0 0 31 31 6; $ib = New-Object System.Drawing.SolidBrush($Col.Lid); $ig.FillPath($ib, $ip)
$yb = New-Object System.Drawing.SolidBrush($Col.Yellow); $ig.FillRectangle($yb, 5, 11, 22, 10)
$ig.Dispose(); $ib.Dispose(); $yb.Dispose(); $ip.Dispose()
$form.Icon = [System.Drawing.Icon]::FromHandle($iconBmp.GetHicon())

function New-Box($paint) {
    $p = New-Object System.Windows.Forms.Panel
    Set-DoubleBuffer $p
    $p.Add_Paint($paint)
    $p.Visible = $false
    $form.Controls.Add($p)
    $p
}
function New-Text($parent, $font, $color, $back) {
    $l = New-Object System.Windows.Forms.Label
    $l.Font = $font; $l.ForeColor = $color; $l.BackColor = $back; $l.UseMnemonic = $false
    $parent.Controls.Add($l)
    $l
}
function Set-ButtonKind($b, $kind) {
    if ($kind -eq 'primary') {
        $b.Font = $Fnt.Primary; $b.BackColor = $Col.Yellow; $b.ForeColor = $Col.Ink
        $b.FlatAppearance.BorderSize = 0
        $b.FlatAppearance.MouseOverBackColor = $Col.YellowHover; $b.FlatAppearance.MouseDownBackColor = $Col.YellowDown
    } else {
        $b.Font = $Fnt.Semi; $b.BackColor = $Col.Case; $b.ForeColor = $Col.Ink
        $b.FlatAppearance.BorderColor = $Col.BtnLine; $b.FlatAppearance.BorderSize = 1
        $b.FlatAppearance.MouseOverBackColor = $Col.BtnHover; $b.FlatAppearance.MouseDownBackColor = $Col.BtnDown
    }
    $b.Tag = $kind
}
function New-UiButton($text, $kind) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text; $b.FlatStyle = 'Flat'; $b.UseVisualStyleBackColor = $false; $b.Cursor = 'Hand'
    Set-ButtonKind $b $kind
    $b.Visible = $false
    $b
}
function Set-ButtonOn($b, [bool]$on) {
    $b.Enabled = $on
    if ($b.Tag -eq 'primary') { $b.BackColor = $(if ($on) { $Col.Yellow } else { $Col.Off }) }
    else { $b.FlatAppearance.BorderColor = $(if ($on) { $Col.BtnLine } else { $Col.Off }); $b.BackColor = $(if ($on) { $Col.Case } else { $Col.Ground }) }
}

# Lid: the name on a strip of white tape.
$lid = New-Box {
    param($s, $e)
    $g = $e.Graphics; Initialize-Graphics $g
    [void](Draw-Label $g 'BMPCC OG HDMI MENU' $Fnt.TapeBig (Get-Px $Pad) (Get-Px 24) $Col.Tape $Col.Ink)
    $vt = "INSTALLER V$Version"; $vw = $g.MeasureString($vt, $Fnt.Tape, 2000, [System.Drawing.StringFormat]::GenericTypographic).Width + 20 * $Px
    [void](Draw-Label $g $vt $Fnt.Tape ($s.Width - (Get-Px $Pad) - $vw) (Get-Px 30) $Col.Tape $Col.Ink)
    $r = New-Object System.Drawing.Rectangle((Get-Px $Pad), (Get-Px 72), (Get-Px $Inner), (Get-Px 36))
    [System.Windows.Forms.TextRenderer]::DrawText($g, 'For the original Blackmagic Pocket Cinema Camera (2013) only. Unofficial: not made or supported by Blackmagic Design.', $Fnt.Small, $r, $Col.LidText, [System.Windows.Forms.TextFormatFlags]'WordBreak,NoPadding')
}
$lid.BackColor = $Col.Lid

# Notice: one message with its own action, only when something needs the user.
$notice = New-Box {
    param($s, $e)
    $g = $e.Graphics; Initialize-Graphics $g
    Draw-CaseFrame $g $s $NoticeEdge[$s.Tag.Kind]
    [void](Draw-Label $g $s.Tag.Label $Fnt.Tape (Get-Px 14) (Get-Px 13) $Col.Ink $Col.Tape)
}
$notice.BackColor = $Col.Case
$noticeText = New-Text $notice $Fnt.Body $Col.Ink $Col.Case
$btnRemove = New-UiButton 'REMOVE PATCH NOW' 'primary'
$notice.Controls.Add($btnRemove)

# Two cases: what is true on this PC, and what each choice puts on the camera.
$casePaint = {
    param($s, $e)
    $g = $e.Graphics; Initialize-Graphics $g
    Draw-CaseFrame $g $s $Col.Line
    [void](Draw-Label $g $s.Tag.Label $Fnt.Tape (Get-Px 14) (Get-Px 14) $Col.Ink $Col.Tape)
    $y = 52
    foreach ($row in $s.Tag.Rows) {
        $x = 16
        [System.Windows.Forms.TextRenderer]::DrawText($g, $row[0], $Fnt.Small, (New-Object System.Drawing.Point((Get-Px $x), (Get-Px $y))), $Col.Muted)
        $color = switch ($row[2]) { 'ok' { $Col.Green } 'bad' { $Col.Red } default { $Col.Ink } }
        if ($row[2] -eq 'ok') { Draw-Tick $g $Col.Green (Get-Px 16) (Get-Px ($y + 21)) (Get-Px 11); $x = 33 }
        $r = New-Object System.Drawing.Rectangle((Get-Px $x), (Get-Px ($y + 17)), ($s.Width - (Get-Px ($x + 12))), (Get-Px 22))
        [System.Windows.Forms.TextRenderer]::DrawText($g, $row[1], $Fnt.Semi, $r, $color, [System.Windows.Forms.TextFormatFlags]'EndEllipsis,NoPadding')
        $y += 42
    }
}
$casePC = New-Box $casePaint; $casePC.BackColor = $Col.Case
$caseCam = New-Box $casePaint; $caseCam.BackColor = $Col.Case

$btnInstall = New-UiButton 'INSTALL HDMI MENU' 'primary'
$btnRevert = New-UiButton 'Revert camera to 2.1' 'secondary'
$btnDone = New-UiButton 'I have closed Camera Setup' 'secondary'
$btnBack = New-UiButton 'Back to start' 'secondary'
$btnClose = New-UiButton 'CLOSE' 'primary'
$form.Controls.AddRange(@($btnInstall, $btnRevert, $btnDone, $btnBack, $btnClose))

$hint = New-Text $form $Fnt.Small $Col.Muted $Col.Ground
$hint.Text = 'Every flash is three steps. The installer does 1 and 3; you do 2 in Camera Setup.'
$hint.Visible = $false

# The three steps, as tape: dashed outline = to come, yellow tape = now, white tape with tick = done.
$script:steps = @('todo', 'todo', 'todo')
$StepInfo = @(
    @('1  ADD PATCH', 'installer, a few seconds'),
    @('2  FLASH CAMERA', 'you, about 15 minutes'),
    @('3  REMOVE PATCH', 'installer, a few seconds'))
$track = New-Box {
    param($s, $e)
    $g = $e.Graphics; Initialize-Graphics $g
    $gap = 8 * $Px; $w = ($s.Width - 2 * $gap) / 3; $ht = $s.Height - 3 * $Px
    $sf = [System.Drawing.StringFormat]::GenericTypographic
    for ($i = 0; $i -lt 3; $i++) {
        $x = $i * ($w + $gap); $st = $script:steps[$i]
        $ink = $Col.Ink
        $state = $g.Save(); $g.TranslateTransform($x, 0)
        switch ($st) {
            'todo' {
                $pen = New-Object System.Drawing.Pen($Col.Dash, [float](1.5 * $Px)); $pen.DashStyle = 'Dash'
                $g.DrawRectangle($pen, [float](1 * $Px), [float](1 * $Px), [float]($w - 2 * $Px), [float]($ht - 2 * $Px)); $pen.Dispose()
                $ink = $Col.Muted
            }
            'fail' {
                $pen = New-Object System.Drawing.Pen($Col.Red, [float](1.5 * $Px))
                $g.DrawRectangle($pen, [float](1 * $Px), [float](1 * $Px), [float]($w - 2 * $Px), [float]($ht - 2 * $Px)); $pen.Dispose()
                $ink = $Col.Red
            }
            default {
                $fill = if ($st -eq 'now') { $Col.Yellow } else { $Col.Tape }
                $b = New-Object System.Drawing.SolidBrush($fill); $g.FillRectangle($b, 0, 0, $w, $ht)
                $b.Dispose()
                if ($st -eq 'done') { Draw-Tick $g $Col.Green ($w - 24 * $Px) (14 * $Px) (12 * $Px) }
            }
        }
        $tb = New-Object System.Drawing.SolidBrush($ink)
        $g.DrawString($StepInfo[$i][0], $Fnt.StepName, $tb, 11 * $Px, 7 * $Px, $sf)
        $sub = if ($i -eq 1 -and $script:step2Sub) { $script:step2Sub } else { $StepInfo[$i][1] }
        $g.DrawString($sub, $Fnt.Small, $tb, 11 * $Px, 27 * $Px, $sf)
        $tb.Dispose(); $g.Restore($state)
    }
}
$track.BackColor = $Col.Ground

$sep = New-Object System.Windows.Forms.Panel; $sep.BackColor = $Col.Line; $sep.Visible = $false; $form.Controls.Add($sep)
$revertText = New-Text $form $Fnt.Body $Col.Ink $Col.Ground
$revertText.Text = "Put Blackmagic's stock firmware 2.1 back on the camera. Same three steps."
$revertText.Visible = $false

# Flash and done panels: one white case that owns the window while it is shown.
$bigCase = New-Box {
    param($s, $e)
    $g = $e.Graphics; Initialize-Graphics $g
    Draw-CaseFrame $g $s $Col.Line
    [void](Draw-Label $g $s.Tag.Label $Fnt.Tape (Get-Px 14) (Get-Px 14) $Col.Ink $Col.Tape)
    if ($s.Tag.Rule) {
        $pen = New-Object System.Drawing.Pen($Col.Line, [float]$Px)
        $g.DrawLine($pen, (Get-Px 16), (Get-Px $s.Tag.Rule), ($s.Width - (Get-Px 16)), (Get-Px $s.Tag.Rule)); $pen.Dispose()
    }
}
$bigCase.BackColor = $Col.Case
$bigText = New-Text $bigCase $Fnt.Body $Col.Ink $Col.Case
$bigStatus = New-Text $bigCase $Fnt.Semi $Col.Ink $Col.Case

# ---- views
$script:view = 'idle'
$script:what = $null          # 'install' | 'revert' while Camera Setup is open for the flash, then on the done view
$script:seenRunning = $false
$script:noticeState = $null    # @{ Kind; Label; Text; Fix } or $null
$script:removedNow = $false
$script:cancelledNow = $false
$script:openedAt = $null
$script:step2Sub = $null

function Set-Box($c, [double]$x, [double]$w, [double]$ht, [double]$gap) {
    $script:y += $gap
    $c.SetBounds((Get-Px $x), (Get-Px $script:y), (Get-Px $w), (Get-Px $ht)); $c.Visible = $true
    $script:y += $ht
}
function Set-View($v) {
    $script:view = $v
    $form.SuspendLayout()
    foreach ($c in @($notice, $casePC, $caseCam, $btnInstall, $hint, $track, $sep, $revertText, $btnRevert, $bigCase, $btnDone, $btnBack, $btnClose)) { $c.Visible = $false }
    $lid.SetBounds(0, 0, (Get-Px $WinW), (Get-Px 112)); $lid.Visible = $true
    $script:y = 112
    if ($v -eq 'idle') {
        $n = $script:noticeState
        if ($n) {
            $notice.Tag = $n; $noticeText.Text = $n.Text
            $tw = $Inner - 30
            $th = (Measure-LabelHeight $noticeText (Get-Px $tw)) / $Px
            $noticeText.SetBounds((Get-Px 15), (Get-Px 48), (Get-Px $tw), (Get-Px $th + 2))
            $ht = 48 + $th + 16
            if ($n.Fix) { $btnRemove.SetBounds((Get-Px 15), (Get-Px $ht - 4), (Get-Px 240), (Get-Px 44)); $btnRemove.Visible = $true; $ht += 54 } else { $btnRemove.Visible = $false }
            Set-Box $notice $Pad $Inner $ht 24
            $notice.Invalidate()
        } else {
            $half = ($Inner - 14) / 2
            Set-Box $casePC $Pad $half 182 24
            $script:y -= 182; Set-Box $caseCam ($Pad + $half + 14) $half 182 0
            $casePC.Invalidate(); $caseCam.Invalidate()
        }
        Set-Box $btnInstall $Pad $Inner 58 20
        Set-Box $hint $Pad $Inner 20 12
        Set-Box $track $Pad $Inner 48 6
        Set-Box $sep $Pad $Inner 1 26
        Set-Box $revertText $Pad 330 44 16
        $script:y -= 44; Set-Box $btnRevert ($Pad + $Inner - 206) 206 40 2; $script:y += 2
    } else {
        $bigCase.Tag = @{ Label = $(if ($v -eq 'flash') { if ($script:what -eq 'install') { 'FLASHING THE HDMI MENU' } else { 'FLASHING STOCK FIRMWARE 2.1' } } else { 'DONE: CAMERA SETUP IS BACK TO NORMAL' }) }
        $tw = $Inner - 32
        $th = (Measure-LabelHeight $bigText (Get-Px $tw)) / $Px
        $bigText.SetBounds((Get-Px 16), (Get-Px 52), (Get-Px $tw), (Get-Px $th + 2))
        $ht = 52 + $th + 14
        if ($v -eq 'flash') { $bigCase.Tag.Rule = $ht; $bigStatus.SetBounds((Get-Px 16), (Get-Px ($ht + 12)), (Get-Px $tw), (Get-Px 22)); $bigStatus.Visible = $true; $ht += 46 } else { $bigStatus.Visible = $false }
        Set-Box $track $Pad $Inner 48 24
        Set-Box $bigCase $Pad $Inner $ht 16
        $bigCase.Invalidate()
        if ($v -eq 'flash') {
            Set-Box $btnDone ($Pad + $Inner - 240) 240 40 18
        } else {
            Set-Box $btnClose ($Pad + $Inner - 160) 160 46 18
            $script:y -= 46; Set-Box $btnBack ($Pad + $Inner - 160 - 12 - 150) 150 46 0
        }
    }
    $track.Invalidate()
    $form.AutoScrollMinSize = New-Object System.Drawing.Size(0, (Get-Px ($script:y + 26)))
    $form.ClientSize = New-Object System.Drawing.Size((Get-Px $WinW), (Get-Px ($script:y + 26)))
    # Never taller than the screen: at high scaling the window scrolls instead of losing its bottom.
    $wa = [System.Windows.Forms.Screen]::FromControl($form).WorkingArea
    if ($form.Height -gt $wa.Height) { $form.Height = $wa.Height; if ($form.Top -lt $wa.Top -or $form.Bottom -gt $wa.Bottom) { $form.Top = $wa.Top } }
    $form.ResumeLayout()
}

function Show-Error($msg) { [void][System.Windows.Forms.MessageBox]::Show($msg, 'BMPCC OG HDMI Menu', 'OK', 'Error') }

function Update-Status {
    if ($script:view -ne 'idle') { return }
    $pcRow = @('Camera Setup', '10.2 found, normal', 'ok')
    $n = $null; $on = $true
    $script:steps = @('todo', 'todo', 'todo'); $script:step2Sub = $null
    try {
        if (-not (Test-Path -LiteralPath $DstDll)) {
            $pcRow = @('Camera Setup', 'Not found', 'bad'); $on = $false
            $n = @{ Kind = 'bad'; Label = 'CAMERA SETUP NOT FOUND'; Text = "Install Blackmagic Camera Setup 10.2 from Blackmagic's support page (Windows lists it as 'Blackmagic Camera Utility 10.2'), then open this installer again." }
        } else {
            $st = Get-State
            if ($st.Dll -eq 'unknown') {
                $pcRow = @('Camera Setup', 'Not version 10.2', 'bad'); $on = $false
                $n = @{ Kind = 'bad'; Label = 'NEEDS CAMERA SETUP 10.2'; Text = "A different Camera Setup version is installed. This installer works with Camera Setup 10.2 only. Install 10.2 from Blackmagic's support page, then open this installer again. Nothing was changed." }
            } elseif ((Get-CamSetupProcess).Count) {
                $pcRow = @('Camera Setup', 'Open: close it to continue', 'warn'); $on = $false
                $n = @{ Kind = 'warn'; Label = 'CLOSE CAMERA SETUP'; Text = 'Blackmagic Camera Setup is open. Close it, then come back to this window.' }
            } elseif ($st.Dll -ne 'stock') {
                $pcRow = @('Camera Setup', 'Patch still in place', 'warn')
                $n = @{ Kind = 'warn'; Label = 'CAMERA SETUP IS STILL PATCHED'; Fix = $true; Text = 'Last time the patch was not removed, so Camera Setup is still set up for flashing. Removing it only changes files on this PC: your camera keeps the firmware it has now. To put stock 2.1 on the camera, use Revert below.' }
            } elseif ($st.Bin -ne 'stock') {
                $pcRow = @('Camera Setup', 'Pocket firmware file changed', 'warn')
                $n = @{ Kind = 'warn'; Label = 'CAMERA SETUP HAS ANOTHER FIRMWARE FILE'; Fix = $true; Text = "Camera Setup's Pocket firmware file is not Blackmagic's stock 2.1. Putting the stock file back only changes files on this PC (a copy of the other file is kept); your camera keeps the firmware it has now." }
            } elseif ($script:cancelledNow) {
                $n = @{ Kind = 'warn'; Label = 'NOTHING WAS FLASHED'; Text = 'Camera Setup was not seen running, so nothing was flashed. The patch was removed again; your camera was not changed.' }
            } elseif ($script:removedNow) {
                $n = @{ Kind = 'ok'; Label = 'PATCH REMOVED'; Text = 'Camera Setup is back to normal. Your camera was not changed.' }
            }
        }
    } catch {
        $n = @{ Kind = 'bad'; Label = 'SOMETHING WENT WRONG'; Text = $_.Exception.Message }
    }
    $script:noticeState = $n
    $casePC.Tag = @{ Label = 'THIS PC'; Rows = @($pcRow, @('During a flash', 'Patch added, then removed', '')) }
    $caseCam.Tag = @{ Label = 'CAMERA'; Rows = @(@('Install gives', 'HDMI menu (stock 2.1 + menu)', ''), @('Revert gives', "Blackmagic's stock firmware 2.1", ''), @('Last flash from this PC', (Get-LastFlashText), '')) }
    $btnRemove.Text = if ($n -and $n.Label -like '*ANOTHER*') { 'PUT STOCK FILE BACK' } else { 'REMOVE PATCH NOW' }
    # One dominant action per state: while a fix is offered, it carries the yellow and Install steps back.
    Set-ButtonKind $btnInstall $(if ($n -and $n.Fix) { 'secondary' } else { 'primary' })
    Set-ButtonOn $btnInstall $on; Set-ButtonOn $btnRevert $on
    Set-View 'idle'
}

$DoneInstallText = "Now check the camera: connect an HDMI monitor and press MENU. The menu should fill the HDMI screen.`n`n" +
    "If MENU shows only on the camera's screen, the flash did not finish: choose Install again.`n`n" +
    "If the camera does not start, choose Revert camera to 2.1."

$checklist = "Before you continue:`n`n" +
    "  - Battery charged, and the camera plugged into mains or another constant external power source.`n" +
    "    If power is lost during the flash, you risk bricking the camera.`n" +
    "  - SD card out of the camera`n" +
    "  - USB cable straight to the PC (on a desktop, a port on the back; no hub)`n" +
    "  - Camera switched on`n`n" +
    "Flashing firmware is at your own risk. This is not made or supported by Blackmagic Design.`n`nContinue?"

function Set-FlashStatus {
    if ($script:seenRunning) {
        $min = if ($script:openedAt) { [int][Math]::Floor(((Get-Date) - $script:openedAt).TotalMinutes) } else { 0 }
        $bigStatus.Text = "Camera Setup is open ($min min). Flash, then close it."
        $script:step2Sub = "you, $min of about 15 min"
        $track.Invalidate()
    } else {
        $bigStatus.Text = 'Waiting for Camera Setup to open...'
    }
    Set-ButtonOn $btnDone $script:seenRunning
}

function Start-Flash($what) {
    $title = if ($what -eq 'install') { 'Install HDMI menu' } else { 'Revert camera to stock firmware 2.1' }
    if ([System.Windows.Forms.MessageBox]::Show($checklist, $title, 'OKCancel', 'Information') -ne 'OK') { return }
    try { Invoke-Prepare $what } catch { Write-Log "FAILED: $($_.Exception.Message)"; Show-Error $_.Exception.Message; Update-Status; return }
    $script:removedNow = $false; $script:cancelledNow = $false
    $script:what = $what; $script:seenRunning = $false; $script:openedAt = $null
    $script:steps = @('done', 'now', 'todo')
    $bigText.Text = "In Camera Setup, select the Pocket and click Update Now. Leave the camera, cable and PC alone for about 15 minutes.`n`n" +
        "At the end Camera Setup should say the update finished. If it says 'Update Failed', the firmware was not completely written: switch the camera off and on, then flash again. If it does not start, choose Revert camera to 2.1 here afterwards.`n`n" +
        "Then close Camera Setup. Step 3 runs by itself."
    Set-FlashStatus
    Set-View 'flash'
    try { Start-CameraSetup } catch { $bigStatus.Text = 'Open Blackmagic Camera Setup from the Start menu.'; Set-ButtonOn $btnDone $false }
    $timer.Start()
}

function Complete-Flash {
    $timer.Stop()
    $what = $script:what
    if (-not $script:seenRunning) {
        # Camera Setup never ran, so nothing was flashed: take the patch out again and go back to the start.
        try { Invoke-Restore } catch { Write-Log "FAILED: $($_.Exception.Message)"; Show-Error $_.Exception.Message }
        $script:view = 'idle'; $script:what = $null; $script:cancelledNow = $true
        Update-Status
        return
    }
    try {
        Invoke-Restore
    } catch {
        Write-Log "FAILED: $($_.Exception.Message)"
        $script:view = 'idle'; $script:what = $null
        Show-Error ("Could not remove the patch from Camera Setup: " + $_.Exception.Message + "`n`nClose Camera Setup if it is open, then use 'Remove patch now' in this window.")
        Update-Status
        return
    }
    Save-LastFlash $what
    $script:steps = @('done', 'done', 'done')
    $bigText.Text = if ($what -eq 'install') {
        $DoneInstallText
    } else {
        "Now check the camera: press MENU. The menu should show only on the camera's own screen again. The camera is on Blackmagic's stock firmware 2.1."
    }
    $script:step2Sub = $null
    Set-View 'done'
    $form.AcceptButton = $btnClose
    # Bring the window back in front of whatever the user was looking at.
    $form.TopMost = $true; $form.Activate(); $form.TopMost = $false
}

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 2000
$timer.Add_Tick({
    $running = (Get-CamSetupProcess).Count -gt 0
    if ($running) { if (-not $script:seenRunning) { $script:seenRunning = $true; $script:openedAt = Get-Date }; Set-FlashStatus }
    elseif ($script:seenRunning) { Complete-Flash }
})

$btnInstall.Add_Click({ Start-Flash 'install' })
$btnRevert.Add_Click({ Start-Flash 'revert' })
$btnRemove.Add_Click({
    try { Invoke-Restore; $script:removedNow = $true; $script:cancelledNow = $false }
    catch { Write-Log "FAILED: $($_.Exception.Message)"; Show-Error $_.Exception.Message }
    Update-Status
})
$btnDone.Add_Click({
    if ((Get-CamSetupProcess).Count) { [void][System.Windows.Forms.MessageBox]::Show('Finish the flash, then close Camera Setup.', 'BMPCC OG HDMI Menu', 'OK', 'Information'); return }
    Complete-Flash
})
$btnBack.Add_Click({ $script:what = $null; $script:steps = @('todo', 'todo', 'todo'); $form.AcceptButton = $null; $script:view = 'idle'; Update-Status })
$btnClose.Add_Click({ $form.Close() })
$form.Add_Activated({ if ($script:view -eq 'idle') { Update-Status } })
$form.Add_FormClosing({
    param($sender, $ev)
    if ($script:view -eq 'flash') {
        if ((Get-CamSetupProcess).Count) {
            $r = [System.Windows.Forms.MessageBox]::Show("Camera Setup is still open. If you close this window now, step 3 (remove patch) does not run. Open this installer again afterwards and it offers to remove the patch.`n`nClose anyway?", 'BMPCC OG HDMI Menu', 'YesNo', 'Warning')
            if ($r -ne 'Yes') { $ev.Cancel = $true }
        } elseif ($script:seenRunning) { Complete-Flash; $ev.Cancel = $true }
        else { Complete-Flash }
    }
})

Update-Status
if ($Snapshot) {
    if ($SnapshotView -eq 'flash') {
        $script:what = 'install'; $script:steps = @('done', 'now', 'todo'); $script:seenRunning = $true; $script:openedAt = (Get-Date).AddMinutes(-6)
        $bigText.Text = "In Camera Setup, select the Pocket and click Update Now. Leave the camera, cable and PC alone for about 15 minutes.`n`n" +
            "At the end Camera Setup should say the update finished. If it says 'Update Failed', the firmware was not completely written: switch the camera off and on, then flash again. If it does not start, choose Revert camera to 2.1 here afterwards.`n`n" +
            "Then close Camera Setup. Step 3 runs by itself."
        Set-View 'flash'; Set-FlashStatus
    } elseif ($SnapshotView -eq 'done') {
        $script:what = 'install'; $script:steps = @('done', 'done', 'done')
        $bigText.Text = $DoneInstallText
        Set-View 'done'
    }
    $form.Add_Shown({
        $form.Refresh()
        $bmp = New-Object System.Drawing.Bitmap($form.Width, $form.Height)
        $form.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle(0, 0, $form.Width, $form.Height)))
        $bmp.Save($Snapshot); $script:view = 'idle'; $form.Close()
    })
}
try { Write-Log "window opened (installer $Version)" } catch {}
[void]$form.ShowDialog()
