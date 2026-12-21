#!/bin/bash
# BMPCC OG HDMI Menu - Mac installer (UNTESTED on a real Mac; see README).
# Double-click. Choose "Install HDMI menu" or "Revert camera to stock firmware 2.1".
# For either choice it prepares Blackmagic Camera Setup 10.2 (patched updater + chosen firmware), opens a re-signed
# copy of Camera Setup for the flash, and when that copy is quit puts Camera Setup's own files back to stock.
#
# Why a copy of the app: macOS only lets the stock Camera Setup load updater files signed by Blackmagic. The patched
# updater is signed on this Mac ("ad-hoc"), so a copy of Camera Setup is re-signed the same way to load it. The
# original app is never changed. The copy and the patched updater are removed again after the flash.
#
# Safety rules: every file is SHA-256 checked; only known files are replaced; an unknown data-bd73.bin is kept in
# the backup folder; stock copies are kept in /Library/Application Support/BMPCC HDMI Menu/stock.
#
# Test hooks (not needed by users): HM_ROOT=<dir> prefixes every system path, HM_NO_CODESIGN=1 skips codesign,
# and "--root <prepare install|prepare revert|restore|state>" runs one step without dialogs.

VERSION="1.1"
R="${HM_ROOT:-}"

CAM="$R/Library/Application Support/Blackmagic Design/Cameras/AdminUtility/PlugIns/Cameras"
PLUG="$CAM/libLegacyCameraPlugin.dylib"
BIN="$CAM/Resources/data-bd73.bin"
APP="$R/Applications/Blackmagic Cameras/Blackmagic Camera Setup.app"
DATA="$R/Library/Application Support/BMPCC HDMI Menu"
COPY="$DATA/Blackmagic Camera Setup (HDMI Menu).app"
STOCK="$DATA/stock"
OTHER="$DATA/other"
LOG="$DATA/installer.log"
LAST="$DATA/last-flash.txt"   # "install|revert YYYY-MM-DD", same format as the Windows installer

STOCK_PLUG="a56a7adbe670bec8e17feb0c70c677678eafa48912ad6b2160f446dfad78217a"   # Camera Setup 10.2 (Mac)
PATCHED_PLUG="394aca8cb6709a5227b9c95468f787eb24770d59a5fb717f2960d05c6d5b4269" # patch v2, before ad-hoc signing
STOCK_BIN="652f9da909706cace1ca24b4eb14b7ce4504c2cabce5999ebc54ffc6dc7f162c"    # Pocket firmware 2.1
MOD_BIN="4d09ee4b677aeec810e2fe95955ece68642f0e24bd093b3f2eb4f4c74446e85c"      # HDMI menu v1.0
# Updater patch v2, both slices (fat-file offsets; see TECHNICAL.md "Mac updater patch"):
# 1. VisibleUSBCamera::firmwareUpdateAvailable answers "update available" -> Update is offered.
# 2. CameraFirmwareUpdate::onDeviceReady (after the flash) asks the camera's own firmwareIsCurrent():
#    current -> success; not current or no camera -> "Update Failed".
PATCHES="
0x1c78c  b001
0x13b42  488b7b20488b7f104885ff7417488b07ff505084c0740d488b7b20e8ee9500006a02eb026a035e488b7b184883c4085b5de908790000cccccccccccccccc
0x3a5a00 20008052
0x39cb30 601240f9000840f9a00000b4080040f9082940f900013fd68000003761008052050000141f2003d5
"

HERE="$(cd "$(dirname "$0")" && pwd)"
TITLE="BMPCC OG HDMI Menu"

sha() {
    [ -f "$1" ] || { echo missing; return; }
    if command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1" | cut -d' ' -f1; else sha256sum "$1" | cut -d' ' -f1; fi
}
log() { mkdir -p "$DATA"; echo "$(date +%Y-%m-%dT%H:%M:%S)  $*" >> "$LOG"; echo "$*"; }
die() { mkdir -p "$DATA" 2>/dev/null && echo "$(date +%Y-%m-%dT%H:%M:%S)  FAILED: $*" >> "$LOG"; echo "FAILED: $*" >&2; exit 1; }
check() { # file want what
    local got; got="$(sha "$1")"
    [ "$got" = "$2" ] || die "$3 check failed: $1 has hash $got, expected $2."
    log "ok  $3  ${got:0:16}...  $1"
}
copy_checked() { # src dst want what
    [ "$(sha "$1")" = "$3" ] || die "$4: source file $1 has the wrong hash. Nothing was written."
    cp "$1" "$2.hdmimenu-tmp" && check "$2.hdmimenu-tmp" "$3" "$4 (copy)" && mv -f "$2.hdmimenu-tmp" "$2" || die "$4: copy failed."
    xattr -c "$2" 2>/dev/null
    check "$2" "$3" "$4"
}
app_running() { pgrep -f "Blackmagic Camera Setup.*\.app/Contents/MacOS/" >/dev/null 2>&1; }
our_plugin() { [ -f "$DATA/installed-plugin.sha256" ] && [ "$(sha "$PLUG")" = "$(cat "$DATA/installed-plugin.sha256")" ]; }

find_fw() {
    local p
    for p in "$HERE/files/bd73_21_HDMIMENU.bin" "$HERE/../../firmware/bd73_21_HDMIMENU.bin"; do
        if [ -f "$p" ]; then
            [ "$(sha "$p")" = "$MOD_BIN" ] || die "The HDMI menu firmware file is damaged ($p). Download the installer again."
            echo "$p"; return
        fi
    done
    die "The HDMI menu firmware file (bd73_21_HDMIMENU.bin) was not found next to the installer. Unzip the whole download first."
}

# ------------------------------------------------------------------ root steps
save_stock() {
    mkdir -p "$STOCK"
    if [ "$(sha "$STOCK/libLegacyCameraPlugin.dylib")" != "$STOCK_PLUG" ] && [ "$(sha "$PLUG")" = "$STOCK_PLUG" ]; then
        cp "$PLUG" "$STOCK/libLegacyCameraPlugin.dylib"; check "$STOCK/libLegacyCameraPlugin.dylib" "$STOCK_PLUG" "stock updater backup"
    fi
    if [ "$(sha "$STOCK/data-bd73.bin")" != "$STOCK_BIN" ] && [ "$(sha "$BIN")" = "$STOCK_BIN" ]; then
        cp "$BIN" "$STOCK/data-bd73.bin"; check "$STOCK/data-bd73.bin" "$STOCK_BIN" "stock firmware backup"
    fi
}
stock_plug_src() {
    local p; for p in "$STOCK/libLegacyCameraPlugin.dylib" "$PLUG"; do [ "$(sha "$p")" = "$STOCK_PLUG" ] && { echo "$p"; return; }; done
    die "The stock Camera Setup updater file was not found. Reinstall Blackmagic Camera Setup 10.2, then run this again."
}
stock_bin_src() {
    local p; for p in "$STOCK/data-bd73.bin" "$BIN"; do [ "$(sha "$p")" = "$STOCK_BIN" ] && { echo "$p"; return; }; done
    die "The stock Pocket firmware 2.1 file was not found. Reinstall Blackmagic Camera Setup 10.2, then run this again."
}
keep_unknown_bin() {
    local cur; cur="$(sha "$BIN")"
    case "$cur" in "$STOCK_BIN"|"$MOD_BIN"|missing) return ;; esac
    mkdir -p "$OTHER"
    local keep="$OTHER/data-bd73-${cur:0:8}.bin"
    [ -f "$keep" ] || { cp "$BIN" "$keep"; check "$keep" "$cur" "kept unknown firmware"; }
    log "kept unknown data-bd73.bin ($cur) as $keep"
}
precheck() {
    [ -f "$PLUG" ] && [ -d "$APP" ] || die "Blackmagic Camera Setup 10.2 was not found on this Mac. Install it from Blackmagic's support page, then run this again."
    local p; p="$(sha "$PLUG")"
    [ "$p" = "$STOCK_PLUG" ] || our_plugin || die "This installer works with Blackmagic Camera Setup 10.2 only, and a different version is installed. Install Camera Setup 10.2, then run this again. Nothing was changed."
    [ -f "$BIN" ] || die "Camera Setup's Pocket firmware file is missing. Reinstall Blackmagic Camera Setup 10.2."
    app_running && die "Please quit Blackmagic Camera Setup first, then try again."
    return 0
}

do_prepare() { # install | revert
    log "==== PREPARE $1 (installer $VERSION)"
    local fw=""
    if [ "$1" = install ]; then fw="$(find_fw)" || exit 1; fi
    precheck
    save_stock
    local sbin splug; sbin="$(stock_bin_src)" || exit 1; splug="$(stock_plug_src)" || exit 1

    # Patched updater: copy of the stock file, 4 small edits, hash checked, then signed ad-hoc.
    local tmp="$DATA/libLegacyCameraPlugin.patched.dylib" off hex
    cp "$splug" "$tmp" || die "copy failed"
    while read -r off hex; do
        [ -n "$off" ] || continue
        printf "$(printf '%s' "$hex" | sed 's/../\\x&/g')" | dd of="$tmp" bs=1 seek=$((off)) conv=notrunc 2>/dev/null
    done <<< "$PATCHES"
    check "$tmp" "$PATCHED_PLUG" "patched updater (before signing)"
    if [ -z "$HM_NO_CODESIGN" ]; then
        codesign --force --sign - "$tmp" >/dev/null 2>&1 || die "Could not sign the patched updater (codesign)."
        codesign --verify "$tmp" >/dev/null 2>&1 || die "The signed patched updater did not verify."
    fi

    # Re-signed copy of Camera Setup that may load it. The original app is not changed.
    if [ ! -d "$COPY" ]; then
        log "making the Camera Setup copy (this can take a minute)"
        ditto "$APP" "$COPY" || die "Could not copy Blackmagic Camera Setup."
        touch "$DATA/copy-made-by-installer"
        if [ -z "$HM_NO_CODESIGN" ]; then
            codesign --force --deep --sign - "$COPY" >/dev/null 2>&1 || die "Could not sign the Camera Setup copy (codesign)."
            codesign --verify --deep "$COPY" >/dev/null 2>&1 || die "The Camera Setup copy did not verify."
        fi
        xattr -dr com.apple.quarantine "$COPY" 2>/dev/null
    fi

    keep_unknown_bin
    local signed; signed="$(sha "$tmp")"
    cp "$tmp" "$PLUG.hdmimenu-tmp" && mv -f "$PLUG.hdmimenu-tmp" "$PLUG" || die "Could not install the patched updater."
    check "$PLUG" "$signed" "patched updater"
    echo "$signed" > "$DATA/installed-plugin.sha256"
    rm -f "$tmp"
    if [ "$1" = install ]; then copy_checked "$fw" "$BIN" "$MOD_BIN" "HDMI menu firmware"
    else copy_checked "$sbin" "$BIN" "$STOCK_BIN" "stock firmware 2.1"; fi
    log "PREPARED $1"
}

do_restore() {
    log "==== RESTORE Camera Setup"
    app_running && die "Please quit Blackmagic Camera Setup first, then try again."
    [ -f "$PLUG" ] || die "Blackmagic Camera Setup was not found on this Mac."
    [ "$(sha "$PLUG")" = "$STOCK_PLUG" ] || our_plugin || die "The installed Camera Setup is not version 10.2. Nothing was changed."
    save_stock
    local splug sbin; splug="$(stock_plug_src)" || exit 1; sbin="$(stock_bin_src)" || exit 1
    [ "$(sha "$PLUG")" = "$STOCK_PLUG" ] || copy_checked "$splug" "$PLUG" "$STOCK_PLUG" "stock updater"
    [ "$(sha "$BIN")" = "$STOCK_BIN" ] || { keep_unknown_bin; copy_checked "$sbin" "$BIN" "$STOCK_BIN" "stock firmware 2.1"; }
    rm -f "$DATA/installed-plugin.sha256"
    # Remove only the copy this installer made.
    if [ -f "$DATA/copy-made-by-installer" ] && [ -d "$COPY" ]; then rm -rf "$COPY"; log "removed the Camera Setup copy"; fi
    rm -f "$DATA/copy-made-by-installer"
    log "RESTORED"
}

state() { # prints: normal | flash | noapp | otherversion
    [ -f "$PLUG" ] && [ -d "$APP" ] || { echo noapp; return; }
    local p b; p="$(sha "$PLUG")"; b="$(sha "$BIN")"
    if [ "$p" = "$STOCK_PLUG" ] && [ "$b" = "$STOCK_BIN" ] && [ ! -d "$COPY" ]; then echo normal
    elif [ "$p" = "$STOCK_PLUG" ] || our_plugin; then echo flash
    else echo otherversion; fi
}

if [ "$1" = "--root" ]; then
    shift
    case "$1" in
        prepare) do_prepare "$2" ;;
        restore) do_restore && case "$2" in install|revert) echo "$2 $(date +%Y-%m-%d)" > "$LAST"; log "last flash: $2" ;; esac ;;
        state)   state ;;
        *) die "unknown step $1" ;;
    esac
    exit $?
fi

# ------------------------------------------------------------------ user side (dialogs)
asq() { # AppleScript string literal
    local s="${1//\\/\\\\}"; s="${s//\"/\\\"}"; printf '"%s"' "$s"
}
shq() { # shell single-quoted
    printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"
}
dialog() { # text [icon] -> OK only
    osascript -e "display dialog $(asq "$1") with title $(asq "$TITLE") buttons {\"OK\"} default button \"OK\" with icon ${2:-note}" >/dev/null 2>&1
}
confirm() { # text -> 0 if Continue
    osascript -e "button returned of (display dialog $(asq "$1") with title $(asq "$TITLE") buttons {\"Cancel\", \"Continue\"} default button \"Continue\" with icon caution)" 2>/dev/null | grep -q Continue
}
last_flash_text() { # what this Mac last flashed (it cannot see the camera itself)
    local w d name shown
    [ -f "$LAST" ] && read -r w d < "$LAST" || { echo "none yet"; return; }
    case "$w" in install) name="HDMI menu" ;; revert) name="stock firmware 2.1" ;; *) echo "none yet"; return ;; esac
    shown="$(date -j -f %Y-%m-%d "$d" "+%-d %b %Y" 2>/dev/null)" || shown="$d"
    echo "$name, $shown"
}
as_admin() { # runs this script's --root step with the macOS password prompt; prints its output
    local cmd; cmd="/bin/bash $(shq "$HERE/$(basename "$0")") --root $*"
    osascript -e "do shell script $(asq "$cmd") with administrator privileges" 2>&1
}

st="$(state)"
case "$st" in
    noapp) dialog "Blackmagic Camera Setup 10.2 was not found on this Mac.

Install it from Blackmagic's support page, then run this again." stop; exit 1 ;;
    otherversion) dialog "A different Blackmagic Camera Setup version is installed. This installer needs Camera Setup 10.2.

Install Camera Setup 10.2 from Blackmagic's support page, then run this again." stop; exit 1 ;;
esac

ITEMS='{"Install HDMI menu", "Revert camera to stock firmware 2.1"}'
[ "$st" = flash ] && ITEMS='{"Install HDMI menu", "Revert camera to stock firmware 2.1", "Remove patch from Camera Setup (camera not changed)"}'
choice="$(osascript -e "choose from list $ITEMS with title $(asq "$TITLE") with prompt $(asq "For the original Blackmagic Pocket Cinema Camera (2013) only.
Needs Blackmagic Camera Setup 10.2.

Last flash from this Mac: $(last_flash_text)

What do you want to do?") default items {\"Install HDMI menu\"} OK button name \"Continue\"" 2>/dev/null)"
case "$choice" in
    "Install HDMI menu") what=install; target="the HDMI menu" ;;
    "Revert camera to stock firmware 2.1") what=revert; target="stock firmware 2.1" ;;
    "Remove patch from Camera Setup (camera not changed)")
        out="$(as_admin restore)" && dialog "Camera Setup is back to normal." || dialog "Could not put Camera Setup back to normal:

$(echo "$out" | grep FAILED | tail -1)" stop
        exit 0 ;;
    *) exit 0 ;;
esac

confirm "Before you continue:

- Battery charged and the mains power adapter plugged in
- SD card out of the camera
- USB cable straight to the Mac (no hub)
- Camera switched on

Flashing firmware is at your own risk. This is not made or supported by Blackmagic Design.

macOS asks for your password next." || exit 0

echo "Preparing Camera Setup..."
out="$(as_admin prepare $what)" || { dialog "Nothing was flashed. The installer stopped:

$(echo "$out" | grep FAILED | tail -1 | sed 's/^FAILED: //')" stop; exit 1; }

dialog "A copy of Camera Setup opens next, with $target ready to flash.

1. Select the Pocket and click Update Now.
2. Do not touch the camera, cable or Mac. It takes about 15 minutes.
3. At the end Camera Setup should say the update finished. 'Update Failed' means the camera did not come back with the new firmware: switch the camera off and on, and if it still does not start, run this installer again and choose 'Revert camera to stock firmware 2.1'.
4. Quit Camera Setup (Cmd+Q). Camera Setup is then put back to normal (macOS asks for your password once more).
5. If the camera does not restart, switch it off and on."

echo "Waiting for Camera Setup to quit..."
open -W "$COPY" || dialog "Could not open the Camera Setup copy. Open it yourself from:
$COPY
then quit it after the flash." caution
# open -W can return early if the app hands off; wait until it is really gone.
while app_running; do sleep 2; done

out="$(as_admin restore $what)"
if echo "$out" | grep -q RESTORED; then
    if [ "$what" = install ]; then
        dialog "Camera Setup is back to normal.

Check the camera: connect an HDMI monitor and press MENU. The menu should fill the HDMI screen.

If MENU still shows only on the camera, the flash did not finish: run this installer again. If the camera does not start, run this installer again and choose 'Revert camera to stock firmware 2.1'."
    else
        dialog "Camera Setup is back to normal.

Check the camera: press MENU. The menu should show only on the camera's own screen again (stock firmware 2.1)."
    fi
else
    dialog "Could not put Camera Setup back to normal:

$(echo "$out" | grep FAILED | tail -1 | sed 's/^FAILED: //')

Run this installer again and choose 'Remove patch from Camera Setup'." stop
fi
