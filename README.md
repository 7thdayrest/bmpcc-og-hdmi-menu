# BMPCC OG HDMI Menu

**See the original Blackmagic Pocket Cinema Camera's menu on your HDMI monitor.**

This is an unofficial firmware mod for the **original Blackmagic Pocket Cinema Camera (2013, "BMPCC OG")**.
Press MENU and the full menu appears on HDMI, large and sharp. Close the menu and HDMI goes back to exactly what
it showed before. You can go back to stock firmware at any time.

Web page with the same guide: **https://7thdayrest.github.io/bmpcc-og-hdmi-menu/**

## Download
| | Installer | Status |
|---|---|---|
| **Windows** | [BMPCC-HDMI-Menu-Windows.zip](https://github.com/7thdayrest/bmpcc-og-hdmi-menu/releases/latest/download/BMPCC-HDMI-Menu-Windows.zip) | Flash route tested on the author's camera |
| **Mac** | [BMPCC-HDMI-Menu-Mac.zip](https://github.com/7thdayrest/bmpcc-og-hdmi-menu/releases/latest/download/BMPCC-HDMI-Menu-Mac.zip) | **Untested: no Mac was available. Testers wanted.** |

One click: open the installer and choose **Install HDMI menu** or **Revert camera to stock firmware 2.1**.
No coding, no Python, no copying files by hand. Both need Blackmagic Camera Setup 10.2.

> [!WARNING]
> Unofficial. Not made, supported or approved by Blackmagic Design. Flashing firmware can leave a camera
> unusable. Read [Risks](#risks-and-disclaimer) before you start. You use this at your own risk.

---

## Contents
- [What it does](#what-it-does)
- [What does not change](#what-does-not-change)
- [Risks and disclaimer](#risks-and-disclaimer)
- [Before you start](#before-you-start)
- [Install](#install)
- [Undo: revert to stock 2.1](#undo-revert-to-stock-21)
- [Check it worked](#check-it-worked)
- [Manual install (without the installer)](#manual-install-without-the-installer)
- [Go back to stock manually](#go-back-to-stock-manually)
- [If Camera Setup says "Update Failed"](#if-camera-setup-says-update-failed)
- [If the camera does not start](#if-the-camera-does-not-start)
- [File hashes](#file-hashes)
- [FAQ](#faq)
- [How it works](#how-it-works)
- [Credits and licence](#credits-and-licence)

## What it does
On stock firmware, the Pocket's menu only shows on the camera's own screen. HDMI shows the picture and the
status overlay, never the menu. With this mod:

- **Change settings while looking at an external monitor or EVF.** Useful when the camera's screen is
  covered by a cage or rig, faces the wrong way on a gimbal or crane, or is hard to see in sunlight.
- **Large and sharp.** The menu is drawn at 2x (1600 x 960 pixels) in the middle of the 1920 x 1080 HDMI picture,
  on black. Readable on small field monitors.
- **Every MENU screen.** The MENU home screen, all four settings tabs (Camera, Audio, Recorder, Display),
  Format prompts, the on-screen keyboard and the metadata (slate) screen.
- **No delay.** HDMI updates at the same moment as the camera's screen.
- **Reversible.** Flash the stock firmware back with Blackmagic Camera Setup. Steps below.

## What does not change
- Recording, codecs, frame rates, audio, live view and playback: all stock.
- The stock HDMI status overlay works as before whenever the menu is closed.
- The FPGA image and the boot code are not touched. Only the camera application changes (797 bytes).

**Limits**
- **While a menu is open, HDMI shows the menu instead of the camera picture.** An external recorder would
  record the menu. Close the menu before recording on an external recorder.
- Based on Blackmagic's firmware **2.1** for the Pocket (the version in Camera Setup 10.2).
- **Does not include the community SD card fix.** Flashing this replaces whatever firmware is on the camera,
  including the SD card fix if you had it.
- Windows and Mac installers. The Mac installer has not been tried on a real Mac yet.

**Test status:** firmware tested on one camera (the author's BMPCC OG), Windows 11, Camera Setup 10.2.
Menu shows on HDMI, large, with no visible pixelation. Longer testing is ongoing.
Installers (v1.1): every install, revert and clean-up step was checked on copies of Camera Setup's files.
The updater patch in v1.1 (success message after a good flash instead of "Update Failed") was confirmed
on real flashes, both Install and Revert. The HDMI menu was checked on two external monitors.
The Mac installer could not be run on a Mac: please report how it goes on the
[Issues page](https://github.com/7thdayrest/bmpcc-og-hdmi-menu/issues).

## Risks and disclaimer
- **Unofficial.** Not made, supported or approved by Blackmagic Design. Not affiliated with Blackmagic Design.
  Blackmagic support will not help with a modified camera.
- **Any firmware flash can go wrong.** The camera could stop working and need recovery or repair.
- **No warranty.** This is provided as is. You use it at your own risk. The authors are not responsible for
  any damage, lost footage or costs.
- **Power loss or a pulled cable during flashing** has not been tested. Use mains power and a direct cable.
- **Original Pocket only** (USB product id bd73). Never use it on the Micro Cinema Camera, Pocket 4K/6K or any
  other camera.
- **Modified updater file.** Camera Setup's updater file (`LegacyCameraPlugin.dll` on Windows,
  `libLegacyCameraPlugin.dylib` on Mac) is patched for the flash so it offers the update, then put back to stock.
  The patched file loses Blackmagic's digital signature. It is made on your own computer from your installed
  copy; it is never shared here.
- **Mac only:** macOS lets the stock Camera Setup load only updater files signed by Blackmagic. The Mac
  installer therefore opens a copy of Camera Setup that is re-signed on your Mac ("ad-hoc") and removes it
  again afterwards. The original app is not changed. Untested.
- **Tested on one camera.** Other units may behave differently.

What has been proven on the test camera:
- The USB update route in this guide was used 7 times on the test camera during development.
- Two early test builds left the camera unable to start. Both times it was put back on stock firmware over
  USB with the steps in [If the camera does not start](#if-the-camera-does-not-start), with no damage. This works because the USB update is handled by a separate USB chip in the
  camera, not by the firmware being replaced.

## Before you start
You need:
1. **An original Blackmagic Pocket Cinema Camera (2013).** Micro Four Thirds mount, micro-HDMI out, no SDI.
   Not the Pocket 4K/6K, not the Micro Cinema Camera.
2. **A Windows PC or a Mac** with **Blackmagic Camera Setup 10.2** installed (on Windows shown as
   "Blackmagic Camera Utility 10.2"). Download it from Blackmagic's support page. The installer refuses
   any other version.
3. **The installer** for your computer (see [Download](#download)).
4. **A USB cable**, the **camera's mains power adapter** and a charged battery.
5. **About 30 minutes.** The flash itself takes about 15 minutes.

Why 10.2: the firmware is the same in every Camera Setup that carries Pocket firmware 2.1, but the updater
patch is made for one exact Camera Setup build. Other versions may be added later.

Two places are used below:
- **Camera Setup folder:**
  `C:\Program Files (x86)\Blackmagic Design\Blackmagic Camera Setup\AdminUtility\PlugIns\Cameras\`
- **Resources folder:** the `Resources` folder inside it.

## Install
**Prepare the camera:** charged battery in, **mains adapter plugged in**, **SD card out**. USB cable straight
to the computer (on a desktop PC, a port on the back; no hub). Camera switched on.

**Windows**
1. Download **BMPCC-HDMI-Menu-Windows.zip**, right-click it and choose **Extract All**.
2. In the extracted folder, double-click **Install HDMI Menu.exe**. If Windows says "Windows protected your PC",
   click **More info > Run anyway**. Click **Yes** when Windows asks for permission. If your antivirus blocks the
   .exe, double-click **Install HDMI Menu.bat** instead (it does the same thing).
3. Click **Install HDMI menu**, read the checklist, click **OK**.
4. Camera Setup opens. Select the Pocket and click **Update Now**. Do not touch anything for about 15 minutes.
5. **At the end Camera Setup should say the update finished.** If it says **"Update Failed"**, the firmware was
   not completely written: see [If Camera Setup says "Update Failed"](#if-camera-setup-says-update-failed).
6. **Close Camera Setup.** The installer puts Camera Setup back to normal by itself and tells you when done.
7. If the camera does not restart by itself, switch it off and on.

**Mac (untested)**
1. Download **BMPCC-HDMI-Menu-Mac.zip** and double-click it to unzip.
2. Double-click **Install HDMI Menu.command**. The first time, macOS blocks it because it is not from a
   registered developer: open **System Settings > Privacy & Security**, scroll down and click **Open Anyway**,
   then confirm. (Older macOS: right-click the file and choose **Open**.)
3. Choose **Install HDMI menu**, read the checklist, enter your Mac password.
4. A copy of Camera Setup opens. Select the Pocket and click **Update Now**. Wait about 15 minutes.
   Camera Setup should say the update finished ("Update Failed": see
   [below](#if-camera-setup-says-update-failed)).
5. **Quit Camera Setup** (Cmd+Q) and enter your password once more. Camera Setup is put back to normal.

The installer checks every file by its SHA-256 hash, keeps stock copies of Camera Setup's files (Windows:
`C:\ProgramData\BMPCC HDMI Menu`, Mac: `/Library/Application Support/BMPCC HDMI Menu`) and never replaces
a file it does not recognise. If a firmware file it does not know is in Camera Setup (for example another
community build), it keeps a copy there first.

## Undo: revert to stock 2.1
Run the installer again and choose **Revert camera to stock firmware 2.1**. The steps are the same as
installing: Camera Setup opens, **Update Now**, about 15 minutes, Camera Setup says the update finished,
close Camera Setup. The camera is then on Blackmagic's stock firmware 2.1 and Camera Setup is back to normal.

If the installer window was closed during a flash, Camera Setup stays patched. Run the installer again: on Windows it
shows **Camera Setup is still patched** with a **Remove patch now** button (Mac: **Remove patch from Camera Setup**).
This only changes files on the computer; the camera keeps the firmware it has. Only **Revert** puts stock 2.1 on the camera.

## Manual install (without the installer)
Windows only. Needs **Python 3** from [python.org](https://www.python.org/downloads/) (tick
**"Add python.exe to PATH"**) and this repo (**Code > Download ZIP**, unzip).

1. **Close Blackmagic Camera Setup** completely.

2. **Check the firmware file.** Open PowerShell in the unzipped `firmware` folder and run:
   ```powershell
   Get-FileHash .\bd73_21_HDMIMENU.bin
   ```
   The hash must be `4D09EE4B677AEEC810E2FE95955ECE68642F0E24BD093B3F2EB4F4C74446E85C`.
   If it is different, stop and download again.

3. **Back up the two stock files.** Make a folder `Documents\BMPCC stock backup` and copy these into it:
   - `LegacyCameraPlugin.dll` from the Camera Setup folder
   - `data-bd73.bin` from the Resources folder

   Keep this backup. It is your way back.

4. **Make the patched updater.** Open Command Prompt in the unzipped folder (the one with `tools` in it) and run:
   ```bat
   mkdir patched
   python tools\patch_updater.py "C:\Program Files (x86)\Blackmagic Design\Blackmagic Camera Setup\AdminUtility\PlugIns\Cameras\LegacyCameraPlugin.dll" patched\LegacyCameraPlugin.dll
   ```
   It must print `sha256 e565dc88f42b33e3...`. If it says "Refusing", your Camera Setup is not version 10.2:
   stop here.

   *Why:* the mod keeps the stock version number, so normal Camera Setup thinks the camera is up to date and
   never shows the update button. The patch always offers the update, and after the flash it reports success
   once the firmware is written. Camera Setup cannot tell whether the camera then starts: check the camera.

5. **Put the patched updater in place.** Copy `patched\LegacyCameraPlugin.dll` into the Camera Setup folder
   and choose **Replace**. Windows asks for administrator permission: allow it.

6. **Put the mod firmware in place.** Rename `bd73_21_HDMIMENU.bin` to `data-bd73.bin`, copy it into the
   Resources folder and choose **Replace**.

7. **Prepare the camera.** Charged battery in, **mains adapter plugged in**, **SD card out**. Connect the USB
   cable straight to a USB port on the PC (on a desktop, a port on the back; no hub). Turn the camera on.

8. **Flash.** Open Camera Setup, select the Pocket and click **Update Now**. Do not touch the camera, the cable
   or the PC until it finishes. It takes about 15 minutes; the bar goes to 100%.

9. **At the end Camera Setup should say the update finished.** Close Camera Setup. If the camera does not
   restart by itself, switch it off and on. If Camera Setup says **"Update Failed"**, see
   [If Camera Setup says "Update Failed"](#if-camera-setup-says-update-failed).

10. **Optional: put the stock updater back.** This makes Camera Setup work normally again. Copy both files from your
    backup into their folders (DLL to the Camera Setup folder, `data-bd73.bin` to Resources). Keep the
    `patched` folder: you need it to go back to stock later.

## Check it worked
1. Connect an HDMI monitor.
2. Press **MENU**. The menu fills the HDMI screen (large, on black).
3. Move around the menu. HDMI follows each change at once.
4. Close the menu. HDMI shows the normal picture and overlay again.

If MENU still shows only on the camera's screen, the flash did not take: run the installer again (or check the hashes and flash again if you installed manually).

## Go back to stock manually
Easier: use the installer's **Revert camera to stock firmware 2.1** (see [Undo](#undo-revert-to-stock-21)).
This removes the mod and puts Blackmagic's stock firmware 2.1 back.

1. **Close Camera Setup.**
2. **Patched updater in place.** Copy `patched\LegacyCameraPlugin.dll` into the Camera Setup folder (Replace).
   *Why:* the camera reports the stock version number, so the normal updater would say "up to date" and not
   offer the update. If you lost the `patched` folder, repeat manual install step 4.
3. **Stock firmware in place.** Copy `data-bd73.bin` from your backup into the Resources folder (Replace).
   Its hash must be `652F9DA909706CACE1CA24B4EB14B7CE4504C2CABCE5999EBC54FFC6DC7F162C`.
   No backup? Reinstall Camera Setup 10.2, which puts the stock file back, then do step 2 again.
4. **Flash** exactly as in manual install steps 7 to 9 (mains power, SD card out, direct USB, Update Now, about
   15 minutes, Camera Setup says the update finished).
5. **Check:** press MENU. The menu shows only on the camera's screen again. The camera is on stock 2.1.
6. **Put the stock updater back:** copy `LegacyCameraPlugin.dll` from your backup into the Camera Setup folder
   (Replace), or reinstall Camera Setup 10.2.

## If Camera Setup says "Update Failed"
With the current updater patch, "Update Failed! Please check your connections" comes from the USB transfer:
the firmware was not completely written.
1. Close Camera Setup. Switch the camera off and on.
2. Check the connection: mains adapter plugged in, USB cable straight to the computer (on a desktop, a port on
   the back), no hub.
3. Run the installer again and flash again. If the camera does not start, choose **Revert camera to stock
   firmware 2.1** (see also [If the camera does not start](#if-the-camera-does-not-start)).

Camera Setup does not check whether the camera starts after a flash, so a success message means the firmware
was written. Check the camera yourself: after Install, MENU shows on HDMI; after Revert, only on the camera.

Earlier updater patches (v1.0 manual install, patched updater hash `c6f1248d...`, and an unreleased test
version) made Camera Setup say "Update Failed" even when the flash worked. The current patch was confirmed on
real flashes (Install and Revert both said "Update Complete!").

## If the camera does not start
If the camera's screen stays dark after a flash:
1. Keep calm. The USB update route does not depend on the firmware that failed.
   **With the installer:** run it, choose **Revert camera to stock firmware 2.1** and flash. Camera Setup
   offers the update even when the camera's screen is dark. Without the installer:
2. Close Camera Setup. Put **both stock files** back from your backup (or reinstall Camera Setup 10.2).
3. Mains power, direct USB cable, camera switched on.
4. Open Camera Setup. It offers the update even when the camera's screen is dark. Click **Update Now**.
5. When it finishes, the camera starts on stock firmware 2.1.

This was done twice on the test camera, both times successfully. If it does not work for you, contact a
camera repair service.

## File hashes
SHA-256:

| File | Hash |
|---|---|
| `bd73_21_HDMIMENU.bin` (this mod) | `4d09ee4b677aeec810e2fe95955ece68642f0e24bd093b3f2eb4f4c74446e85c` |
| `data-bd73.bin` stock 2.1 (Camera Setup 10.2) | `652f9da909706cace1ca24b4eb14b7ce4504c2cabce5999ebc54ffc6dc7f162c` |
| `LegacyCameraPlugin.dll` stock (Camera Setup 10.2) | `73a3ea555395bc1cccee983a0dc0d964edfa4da4c50c32c2e58b992094ad69c8` |
| `LegacyCameraPlugin.dll` patched by `patch_updater.py` | `e565dc88f42b33e34467176f9c3761d92a0ea6a85656a544a38847a108542be5` |

## FAQ
**Does it work on a Mac?** There is a Mac installer, but it has not been tried on a real Mac yet. The firmware
file in Mac Camera Setup 10.2 is the same stock 2.1 file as on Windows, and the updater check was found and
patched the same way. Please report results on the Issues page.

**Do I need Camera Setup 10.2 exactly?** Yes. The firmware is the same in other versions, but the updater
patch is made for the 10.2 build. The installer refuses other versions and changes nothing.

**Does it work on the Pocket 4K or 6K, or the Micro Cinema Camera?** No. Never flash it to any camera other
than the original Pocket.

**Does it change image quality or recording?** No. Only the menu drawing on HDMI changes.

**Is the SD card fix included?** No. This build is stock 2.1 plus the HDMI menu only.

**Why did Camera Setup always say "Update Failed" before?** The first updater patch skipped the version check
so it could offer the update, and the same check ran again after the flash and reported a failure. The current
patch offers the update and leaves the check after the flash out, so a completely written flash shows success.
See
[If Camera Setup says "Update Failed"](#if-camera-setup-says-update-failed).

**Can I build the firmware myself instead of downloading it?** Yes. See [How it works](#how-it-works).

## How it works
- The update file `data-bd73.bin` holds two parts: the FPGA image (with the boot code) and the camera
  application. This mod changes only the application, 797 bytes in total. The FPGA image is identical to stock.
- The application's file layout (headers, sizes, sections) stays byte-for-byte the same as stock. The new
  code lives in three small routines that the stock firmware never calls.
- Three function pointers are redirected: the camera-screen "present" step (twice) and the HDMI display draw.
  While a MENU screen is open, each new camera-screen picture is converted to HDMI colours, drawn at 2x on
  black and shown on HDMI at once. When the menu closes, the stock HDMI state is restored.

Technical details and how to rebuild the file from your own stock copy: [TECHNICAL.md](TECHNICAL.md).

## Credits and licence
- The community SD card fix project, [Kranski/bmpcc-og-community-firmware](https://github.com/Kranski/bmpcc-og-community-firmware),
  helped confirm the update file layout.
- Reverse engineering done with [Ghidra](https://ghidra-sre.org/).

**Licence.** Scripts and documentation: [MIT](LICENSE). The firmware file in `firmware/` is Blackmagic
Design's work with a small modification. The MIT licence does not cover it, and no ownership of it is
claimed. It is shared free and non-commercially; nobody may sell it. "Blackmagic Design" and
"Pocket Cinema Camera" are trademarks of Blackmagic Design Pty. Ltd., used here only to say which camera
this is for.
