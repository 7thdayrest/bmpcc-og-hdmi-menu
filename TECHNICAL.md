# Technical details

For people who want to check or rebuild the mod. The user guide is in [README.md](README.md).

## Camera
- Original Blackmagic Pocket Cinema Camera (2013), USB product id **0xbd73**, update file `data-bd73.bin`.
- Micro-HDMI is its only video output. The firmware calls HDMI "SDI" (`SDIController`, `SDIDisplay`,
  `SDI*Widget`) because the Pocket application is built from the original Cinema Camera's code base, which
  has SDI. Every "SDI" below means the Pocket's HDMI output.
- The Micro Cinema Camera uses a different file (`data-bda4.bin`) and is not supported.
- The released file contains the model string "Blackmagic Pocket Cinema Camera" and no "Micro Cinema Camera".

## Update file layout
`data-bd73.bin` from Camera Setup 10.2 (stock firmware 2.1), all big-endian:
- `0x00`, 32 bytes: SHA-256(key20 || file[32:]). key20 is 20 bytes inside `LegacyCameraPlugin.dll` at
  VA `0x1800f1798`. The updater checks this hash.
- Then one section per part, each a 48-byte header plus a zlib stream:
  - `+0x00` u16 magic `0xBDBD`, `+0x02` u16 version 1
  - `+0x04` u32 (0 for section 0, `e02ad2ca` for section 1 = application build id)
  - `+0x08` u32 total length including header, `+0x0C` u16 header size `0x30`, `+0x0E` u8 flags (1 = zlib)
  - `+0x10` u32 uncompressed size
  - `+0x14` u32 section checksum: algorithm unknown, but the updater never checks it and never sends it to
    the camera. The camera only receives the decompressed section bytes.
- Section 0 (10,976,364 bytes): Xilinx FPGA bitstream with the boot code. **Unchanged by this mod.**
- Section 1 (1,946,912 bytes): 12-byte prefix + MicroBlaze ELF32 big-endian (the camera application).
- Python zlib level 9, memLevel 8 reproduces Blackmagic's compressed streams byte-for-byte.
  `tools/repack.py selftest` rebuilds the stock file exactly.

## The patch (v3, `tools/fullscreen_patch.py`)
Layout-preserving: ELF header, program headers, section headers, file size and the section prefix are
identical to stock. 797 bytes differ, all inside three routines that nothing in the firmware calls, plus three
vtable words.

| Piece | Address | Size used | Stock content (never called) | New content |
|---|---|---|---|---|
| draw | `0x487d1318` | 296 of 296 B | FAT32 FSInfo sector builder | state flags, `sync` |
| copy | `0x4879f190` | 524 of 564 B | static table pack / unpack pair | palette conversion, LCD present hook |
| sdi  | `0x487a6a9c` | 84 of 176 B | 4:2:2 grey-fill routine | HDMI display draw hook |

Vtable words redirected:
| Address | Stock target | New target |
|---|---|---|
| `0x4887d774` | `0x48807ef0` LCD present | `entry` |
| `0x4887d7a4` | `0x48807ee8` present thunk | `entry_iface` |
| `0x4887f1c8` | `0x48828370` SDIDisplay draw | `sdi_draw` |

Each piece was checked to be one whole function with no references from outside (Ghidra, plus a raw scan of
every branch and immediate in `.text`).

Behaviour:
- "Menu open" = the UI controller's current camera-screen display index is in {0 Keyboard, 4 Dashboard
  (MENU home), 5 Camera, 6 Audio, 7 Recorder, 8 Display, 9/10 Erase disk, 11 Metadata}, mask `0xff1`.
  Index 1 (live view and playback) stays stock.
- On open: HDMI overlay channel 3 is switched on, the camera-screen palette is converted to HDMI format,
  both HDMI buffers are filled with palette index 1 (opaque black).
- Each camera-screen present while open: stock present, then flip the HDMI buffer, copy the 800 x 480 frame at
  2x to (160, 60) = 1600 x 960, and present HDMI. Channel 3 is turned back on if the settings controller
  switched it off (it re-applies the user's overlay setting).
- On close: HDMI buffers cleared, stock HDMI palette back, all HDMI widget caches invalidated, the stock draw
  forced to re-apply its channel state. HDMI looks exactly as before.

PC checks done before the first flash of this build:
1. Byte diff against stock: every changed byte inside the three pieces or the three vtable words.
2. Section 0 identical to stock; section 1 round-trips through unpack/pack; model string present.
3. Ghidra p-code emulation of the patched code (menu open, stays open, close, overlay off, keyboard, erase,
   channel unusable): pass, stack balanced, callee-saved registers preserved.
4. Two rebuilds byte-identical.

## Updater patch (`tools/patch_updater.py`)
Camera Setup decides "up to date" for the Pocket when the camera reports byte `0x1d` and build word
`0xe02ad2ca` (function at VA `0x180009060` in `LegacyCameraPlugin.dll`, CameraFX2USBDevice vtable `+0x48`).
The mod keeps that build word, so the stock updater never offers it.

How the updater uses that check: `VisibleUSBCamera::firmwareUpdateAvailable()` (VA `0x180011a90`) returns
`device != null && [this+0x20] != 0 && !device->firmwareIsCurrent()`; it decides whether Update is offered.
After the flash, `CameraFirmwareUpdate::onDeviceReady()` (VA `0x1800167f0`) calls it again (camera vtable
`+0x58`): true -> status 3 "Update Failed! Please check your connections", false -> `setTimeOnDevice` + status 2
(success). `firmwareIsCurrent` is only reached through `firmwareUpdateAvailable`.

Patch v3 (current; 2 bytes in 2 places, `firmwareIsCurrent` stays stock):
1. `firmwareUpdateAvailable`: at `0x180011aae` (file `0x10eae`) `75 07` (jne) -> `90 90`, so it answers "update
   available" whenever a camera is connected and Update is offered.
2. `onDeviceReady`: at `0x18001680f` (file `0x15c0f`) `75 1c` (jne to status 3) -> `90 90`, so the end of a flash
   always takes the stock success path (`setTimeOnDevice` + status 2). Real USB/write errors still end in
   "Update Failed": they are reported from the flash path, not from `onDeviceReady`.
- Only accepts the stock Camera Setup 10.2 DLL (sha256 `73a3ea55...ad69c8`), output sha256 `e565dc88...542be5`.
- Why no check after the flash: `firmwareIsCurrent` reads live registers through the FX2 chip (register 2 =
  version byte, registers `0xa..0xd` = build word, via the device's `+0x70`/`+0x78` getters). The camera
  application writes them only once it has started. Patch v2 (unreleased, output `3f981c3b...231216`) called
  `firmwareIsCurrent` directly in `onDeviceReady`; on a real flash (menu build -> stock 2.1) it said "Update
  Failed" although the camera then started stock 2.1. So Camera Setup cannot tell from here whether the new
  firmware starts: check the camera.
- **Confirmed on real flashes (2026-12-23):** Revert (menu build -> stock 2.1) and Install (stock -> menu build)
  both ended with "Update Complete!", and the camera came back with the expected firmware each time.

Patch v1 (v1.0 manual install, output `c6f1248d...3ebfe`): the first 6 bytes of `firmwareIsCurrent` (VA
`0x180009060`, file `0x8460`) -> `xor eax,eax; ret; nop; nop; nop`. It offered the update, but the check after the
flash then always said "Update Failed". The Windows installer recognises v1 and v2 files and undoes them.
- The flash itself goes through the camera's FX2 USB chip straight to the SPI flash, independent of the
  camera application. That is why a camera whose application does not start can still be reflashed.

## Mac updater patch (Camera Setup 10.2 for Mac)
- Files (from `Install Cameras 10.2.pkg` > `Cameras.pkg`):
  `/Library/Application Support/Blackmagic Design/Cameras/AdminUtility/PlugIns/Cameras/libLegacyCameraPlugin.dylib`
  (universal x86_64 + arm64, sha256 `a56a7adbe670bec8e17feb0c70c677678eafa48912ad6b2160f446dfad78217a`) and
  `Resources/data-bd73.bin`, which is the **same** stock 2.1 file as on Windows (`652f9da9...`).
- The Mac build keeps its symbols: the check is `BMD::Godzilla::CameraFX2USBDevice::firmwareIsCurrent()`
  (returns bool; for product id `0xbd73` it compares `0x1d` and `0xe02ad2ca`, as on Windows).
- Patch v3, same two changes as on Windows (fat-file offsets; x86_64 slice at `0x4000`, arm64 slice at
  `0x38c000`, VA = offset inside the slice).
  - x86_64 `VisibleUSBCamera::firmwareUpdateAvailable`, `0x1c78c`: `34 01` (`xor al,1`) -> `b0 01` (`mov al,1`).
  - x86_64 `CameraFirmwareUpdate::onDeviceReady`, `0x13b53`: `75 0e` (jne to status 3) -> `90 90`.
  - arm64 `firmwareUpdateAvailable`, `0x3a5a00`: `eor w0,w0,#1` -> `mov w0,#1` (`00 00 00 52` -> `20 00 80 52`).
  - arm64 `onDeviceReady`, `0x39cb40`: `tbz w0,#0,success` -> `b success` (`c0 00 00 36` -> `06 00 00 14`).
  - In all three the stock success path (`setTimeOnDevice`, status 2) is unchanged.
  - Exact bytes: `PATCHES` in `installer/mac/Install HDMI Menu.command`.
  - sha256 after patching, before signing: `cb57aab3b6fcea55ef05be0326b5743056d22e6d1773b875d7b94685eb4c0ef9`.
- Signing: macOS will not run modified arm64 code without a valid signature, so the patched file is signed
  ad-hoc (`codesign --force --sign -`). `Blackmagic Camera Setup.app` uses the hardened runtime (team
  `9ZGFBWLSYP`, no entitlements), which means library validation: it only loads plugins signed by the same
  team. The installer therefore makes a copy of the app in `/Library/Application Support/BMPCC HDMI Menu/`,
  signs the copy ad-hoc without the hardened runtime (`codesign --force --deep --sign -`), and opens that copy
  for the flash. The copy and the patched plugin are removed again afterwards. **Not yet tried on a Mac.**

## Installers (`installer/`)
Both do the same, with every file SHA-256 checked:
1. Refuse unless Camera Setup 10.2 is installed (known updater hash) and Camera Setup is closed.
2. Keep stock copies of the updater and `data-bd73.bin` (Windows `%ProgramData%\BMPCC HDMI Menu\stock`,
   Mac `/Library/Application Support/BMPCC HDMI Menu/stock`). An unknown `data-bd73.bin` is kept in `other`.
3. Patch the updater from the stock copy, put it in place with the chosen firmware (HDMI menu or stock 2.1).
4. Open Camera Setup (Mac: the re-signed copy) and wait until it is closed.
5. Put the stock updater and stock firmware back, so Camera Setup works normally again.
On Windows the stock updater can also be rebuilt from the patched one (v3, v2 or v1; the changed bytes are known), so the way back
never depends on the backup for that file. The stock firmware comes from the backup or from Camera Setup itself;
if neither has it, the installer asks you to reinstall Camera Setup 10.2.

Test switches: `installer.ps1 -NoGui -NoLaunch -Action install|revert|restore -CamDir <dir> -DataDir <dir>`;
Mac: `HM_ROOT=<dir> HM_NO_CODESIGN=1 bash "Install HDMI Menu.command" --root prepare install|prepare revert|restore|state`.
Release zips: `python tools/make_release.py` -> `dist/`. `Install HDMI Menu.exe` is a committed 5 KB launcher that
does what the .bat does; rebuild it with `tools/build_launcher.ps1` (Windows' built-in C# compiler) only when
`installer/windows/launcher/Launcher.cs` changes, so the zips stay reproducible.

## Rebuild the firmware yourself
Needs Python 3 and Camera Setup 10.2 installed. From the repo folder:
```bat
mkdir work
copy "C:\Program Files (x86)\Blackmagic Design\Blackmagic Camera Setup\AdminUtility\PlugIns\Cameras\Resources\data-bd73.bin" work\stock-data-bd73.bin
python tools\repack.py unpack work\stock-data-bd73.bin work
python tools\fullscreen_patch.py
python tools\repack.py pack work\stock-data-bd73.bin work\data-bd73-hdmimenu.bin 1=work\s1_full.bin
certutil -hashfile work\data-bd73-hdmimenu.bin SHA256
```
Copy the **stock** `data-bd73.bin` (hash `652f9da9...`), not one you already replaced. The result must be
`4d09ee4b677aeec810e2fe95955ece68642f0e24bd093b3f2eb4f4c74446e85c`, the same as `firmware/bd73_21_HDMIMENU.bin`.
`repack.py` reads key20 from `work\LegacyCameraPlugin.dll` if present, otherwise from the installed DLL.

Files:
- `tools/fullscreen_patch.py`: builds the v3 patch (`work/s1_full.bin`, `work/app_full.elf`, listing `work/full.lst`).
- `tools/menu_patch.py`: shared constants and helpers; its own build is the first design (did not boot, do not flash).
- `tools/mbasm.py`: small MicroBlaze assembler (`python tools/mbasm.py --selftest`).
- `tools/repack.py`: unpack / pack / check the update file.
- `tools/patch_updater.py`: makes the patched updater DLL.

## History
1. First build put the code in a new area after the data and changed the ELF layout. It wrote fully but the
   camera did not start. Recovered to stock over USB twice.
2. Rebuilt in place (layout identical to stock). A test build with the code present but never called booted.
3. Full in-place build booted; the menu reached HDMI but late and only for the settings tabs.
4. v3 (this release): menu home screen included, HDMI presented directly from the camera-screen hook, full
   screen 2x. Works on the test camera.
