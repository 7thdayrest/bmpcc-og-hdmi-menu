# BMPCC OG HDMI Menu - Windows installer.
# Started by "Install HDMI Menu.bat". Shows a window with two choices:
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
#   -Snapshot <png> (draw the window to a picture and close; no admin needed)
param(
    [ValidateSet('', 'install', 'revert', 'restore')][string]$Action = '',
    [switch]$NoGui,
    [switch]$NoLaunch,
    [string]$Snapshot = '',
    [string]$CamDir = 'C:\Program Files (x86)\Blackmagic Design\Blackmagic Camera Setup',
    [string]$DataDir = (Join-Path $env:ProgramData 'BMPCC HDMI Menu')
)
$ErrorActionPreference = 'Stop'
$Version = '1.1'

# ---------------------------------------------------------------- constants
$H = @{
    stockDll  = '73a3ea555395bc1cccee983a0dc0d964edfa4da4c50c32c2e58b992094ad69c8'  # Camera Setup 10.2
    patchDll  = '3f981c3bb1dc7de53faf566f33e3cfce7bd64a3e943b4a1ed0dde61a98231216'  # updater patch v2
    patchDll1 = 'c6f1248d307da13952a944e742c8a507ae9431b9bb4672fa7984e6694503ebfe'  # updater patch v1 (older)
    stockBin  = '652f9da909706cace1ca24b4eb14b7ce4504c2cabce5999ebc54ffc6dc7f162c'  # Pocket firmware 2.1
    modBin    = '4d09ee4b677aeec810e2fe95955ece68642f0e24bd093b3f2eb4f4c74446e85c'  # HDMI menu v1.0
}
function ConvertFrom-Hex([string]$s) { , [byte[]]($s -split '(..)' -ne '' | ForEach-Object { [Convert]::ToByte($_, 16) }) }
# Updater patch v2 (same as tools/patch_updater.py). Entries: file offset, stock bytes, patched bytes.
# 1. VisibleUSBCamera::firmwareUpdateAvailable answers "update available" -> Update is offered.
# 2. CameraFirmwareUpdate::onDeviceReady (after the flash) asks the camera's own firmwareIsCurrent():
#    current -> success; not current or no camera -> "Update Failed".
$DllEdits = @(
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
        Dll = $(switch ($dll) { $H.stockDll { 'stock' } $H.patchDll { 'patched' } $H.patchDll1 { 'patched' } 'missing' { 'missing' } default { 'unknown' } })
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

# Stock updater bytes: from the backup, the installed stock file, or by undoing a known patch (v2 or v1).
function Get-StockDllBytes {
    foreach ($p in @($BakDll, $DstDll)) {
        if ((Get-Sha $p) -eq $H.stockDll) { return [IO.File]::ReadAllBytes($p) }
    }
    $cur = Get-Sha $DstDll
    # Plain assignments: "$undo = if ..." would unroll the one-entry v1 list.
    $undo = $null
    if ($cur -eq $H.patchDll) { $undo = $DllEdits }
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
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$font     = New-Object System.Drawing.Font('Segoe UI', 10)
$fontBold = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
$fontHead = New-Object System.Drawing.Font('Segoe UI Semibold', 14)

$form = New-Object System.Windows.Forms.Form
$form.Text = 'BMPCC OG HDMI Menu'
$form.Font = $font
$form.AutoScaleMode = 'Dpi'
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.AutoSize = $true
$form.AutoSizeMode = 'GrowAndShrink'
$form.Padding = New-Object System.Windows.Forms.Padding(18)

$panel = New-Object System.Windows.Forms.FlowLayoutPanel
$panel.FlowDirection = 'TopDown'
$panel.WrapContents = $false
$panel.AutoSize = $true
$panel.AutoSizeMode = 'GrowAndShrink'
$form.Controls.Add($panel)

function New-Label($text, $f = $font, $color = [System.Drawing.Color]::Black) {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text; $l.Font = $f; $l.ForeColor = $color
    $l.AutoSize = $true; $l.MaximumSize = New-Object System.Drawing.Size(520, 0)
    $l.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 10)
    $l
}
function New-Button($text, $bold = $false) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text; $b.Width = 520; $b.Height = 44
    if ($bold) { $b.Font = $fontBold }
    $b.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 8)
    $b
}

$head   = New-Label 'BMPCC OG HDMI Menu' $fontHead
$intro  = New-Label "For the original Blackmagic Pocket Cinema Camera (2013) only.`nNeeds Blackmagic Camera Setup 10.2 on this PC."
$status = New-Label '' $font ([System.Drawing.Color]::FromArgb(90, 90, 90))
$btnInstall = New-Button 'Install HDMI menu' $true
$btnRevert  = New-Button 'Revert camera to stock firmware 2.1'
$btnRestore = New-Button 'Put Camera Setup back to normal'
$btnDone    = New-Button 'I have closed Camera Setup'
$btnClose   = New-Button 'Close'
$steps = New-Label '' $font
$panel.Controls.AddRange(@($head, $intro, $status, $steps, $btnInstall, $btnRevert, $btnRestore, $btnDone, $btnClose))
$btnDone.Visible = $false
$steps.Visible = $false

$script:waiting = $null      # 'install' | 'revert' while Camera Setup is open for the flash
$script:seenRunning = $false

function Show-Error($msg) { [void][System.Windows.Forms.MessageBox]::Show($msg, 'BMPCC OG HDMI Menu', 'OK', 'Error') }

function Update-Status {
    try {
        if (-not (Test-Path -LiteralPath $DstDll)) {
            $status.Text = 'Blackmagic Camera Setup 10.2 was not found on this PC. Install it first.'
            $btnInstall.Enabled = $false; $btnRevert.Enabled = $false; $btnRestore.Visible = $false; return
        }
        $s = Get-State
        if ($s.Dll -eq 'unknown') {
            $status.Text = 'A different Camera Setup version is installed. This installer needs Camera Setup 10.2.'
            $btnInstall.Enabled = $false; $btnRevert.Enabled = $false; $btnRestore.Visible = $false; return
        }
        $normal = ($s.Dll -eq 'stock' -and $s.Bin -eq 'stock')
        $status.Text = if ($normal) { 'Camera Setup 10.2 found. Ready.' } else { 'Camera Setup 10.2 found. It is still set up for a flash; "Put Camera Setup back to normal" fixes that.' }
        $btnRestore.Visible = -not $normal
        $btnInstall.Enabled = $true; $btnRevert.Enabled = $true
    } catch { $status.Text = $_.Exception.Message }
}

function Set-WaitingUi($on) {
    $btnInstall.Visible = -not $on; $btnRevert.Visible = -not $on; $btnRestore.Visible = $false
    $btnClose.Visible = -not $on; $btnDone.Visible = $on; $steps.Visible = $on
}

$checklist = "Before you continue:`n`n" +
    "  - Battery charged and the mains power adapter plugged in`n" +
    "  - SD card out of the camera`n" +
    "  - USB cable straight to the PC (on a desktop, a port on the back; no hub)`n" +
    "  - Camera switched on`n`n" +
    "Flashing firmware is at your own risk. This is not made or supported by Blackmagic Design.`n`nContinue?"

function Start-Flash($what) {
    $title = if ($what -eq 'install') { 'Install HDMI menu' } else { 'Revert to stock firmware 2.1' }
    if ([System.Windows.Forms.MessageBox]::Show($checklist, $title, 'OKCancel', 'Information') -ne 'OK') { return }
    try { Invoke-Prepare $what } catch { Write-Log "FAILED: $($_.Exception.Message)"; Show-Error $_.Exception.Message; Update-Status; return }
    $target = if ($what -eq 'install') { 'the HDMI menu' } else { 'stock firmware 2.1' }
    $steps.Text = "Camera Setup is opening with $target ready to flash.`n`n" +
        "1. In Camera Setup, select the Pocket and click Update Now.`n" +
        "2. Do not touch the camera, cable or PC. It takes about 15 minutes.`n" +
        "3. At the end Camera Setup should say the update finished. 'Update Failed' means the camera did not come back with the new firmware: close Camera Setup, switch the camera off and on, and if it still does not start, run this installer again and choose 'Revert camera to stock firmware 2.1'.`n" +
        "4. Close Camera Setup. This window then puts Camera Setup back to normal by itself.`n" +
        "5. If the camera does not restart, switch it off and on."
    $status.Text = 'Waiting for Camera Setup to be closed...'
    $script:waiting = $what; $script:seenRunning = $false
    Set-WaitingUi $true
    try { Start-CameraSetup } catch { $status.Text = "Open Blackmagic Camera Setup from the Start menu. ($($_.Exception.Message))" }
    $timer.Start()
}

function Complete-Flash {
    $timer.Stop()
    $what = $script:waiting; $script:waiting = $null
    try {
        Invoke-Restore
        $msg = if ($what -eq 'install') {
            "Camera Setup is back to normal.`n`nCheck the camera: connect an HDMI monitor and press MENU. The menu should fill the HDMI screen.`n`nIf MENU still shows only on the camera, the flash did not finish: run this installer again. If the camera does not start, run this installer again and choose 'Revert camera to stock firmware 2.1'."
        } else {
            "Camera Setup is back to normal.`n`nCheck the camera: press MENU. The menu should show only on the camera's own screen again (stock firmware 2.1)."
        }
        [void][System.Windows.Forms.MessageBox]::Show($msg, 'Done', 'OK', 'Information')
    } catch {
        Write-Log "FAILED: $($_.Exception.Message)"
        Show-Error ("Could not put Camera Setup back to normal: " + $_.Exception.Message + "`n`nRun the installer again and choose 'Put Camera Setup back to normal'.")
    }
    Set-WaitingUi $false
    Update-Status
}

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 2000
$timer.Add_Tick({
    $running = (Get-CamSetupProcess).Count -gt 0
    if ($running) { $script:seenRunning = $true; $status.Text = 'Camera Setup is open. Flash, then close it.' }
    elseif ($script:seenRunning) { Complete-Flash }
})

$btnInstall.Add_Click({ Start-Flash 'install' })
$btnRevert.Add_Click({ Start-Flash 'revert' })
$btnRestore.Add_Click({
    try { Invoke-Restore; [void][System.Windows.Forms.MessageBox]::Show('Camera Setup is back to normal.', 'Done', 'OK', 'Information') }
    catch { Write-Log "FAILED: $($_.Exception.Message)"; Show-Error $_.Exception.Message }
    Update-Status
})
$btnDone.Add_Click({
    if ((Get-CamSetupProcess).Count) { Show-Error 'Camera Setup is still open. Close it first.'; return }
    Complete-Flash
})
$btnClose.Add_Click({ $form.Close() })
$form.Add_FormClosing({
    param($s, $e)
    if ($script:waiting) {
        if ((Get-CamSetupProcess).Count) {
            $r = [System.Windows.Forms.MessageBox]::Show("Camera Setup is still open. If you close this window now, Camera Setup stays set up for the flash until you run the installer again and choose 'Put Camera Setup back to normal'.`n`nClose anyway?", 'BMPCC OG HDMI Menu', 'YesNo', 'Warning')
            if ($r -ne 'Yes') { $e.Cancel = $true }
        } else { Complete-Flash }
    }
})

Update-Status
if ($Snapshot) {
    $form.Add_Shown({
        $form.Refresh()
        $bmp = New-Object System.Drawing.Bitmap($form.Width, $form.Height)
        $form.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle(0, 0, $form.Width, $form.Height)))
        $bmp.Save($Snapshot); $form.Close()
    })
}
try { Write-Log "window opened (installer $Version)" } catch {}
[void]$form.ShowDialog()
