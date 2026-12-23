# Product

<!-- impeccable:product-schema 1 -->

## Platform

windows-desktop

(Not one of web/ios/android/adaptive: the designed surface is a native Windows window, WinForms drawn from a
single PowerShell script. The Mac installer uses built-in macOS dialogs and is out of design scope.)

## Users
Owners of the original Blackmagic Pocket Cinema Camera (2013, "BMPCC OG") who want the camera's menu to show on
an HDMI monitor. Mostly filmmakers, not programmers. They run the installer alone, with no developer or AI
assistant to explain anything, usually once to install and maybe once to revert. Many will be nervous: they are
flashing firmware on a camera they care about.

## Product Purpose
BMPCC OG HDMI Menu is an unofficial firmware mod (stock firmware 2.1 + 797 changed bytes) that shows the camera's
menu full-screen on HDMI while MENU is open. The Windows installer makes flashing it, or flashing stock 2.1 back,
a one-click job using Blackmagic's own Camera Setup 10.2. Success: the user flashes without confusion, knows at
every moment what is happening to their PC and to their camera, and ends with Camera Setup back to normal.

## Positioning
Fully reversible and verifiable: every file is SHA-256 checked, stock copies are kept, the updater patch is made on
the user's PC from their own Camera Setup files (never downloaded), and the same installer flashes stock 2.1 back.

## Operating Context
- Needs Blackmagic Camera Setup 10.2 (Windows shows it as "Blackmagic Camera Utility 10.2").
- Every flash, install or revert, is the same three steps: (1) the installer adds a patch to Camera Setup, because
  the camera reports the stock version number and unpatched Camera Setup would say "up to date"; (2) the user
  flashes the camera in Camera Setup (Update Now, about 15 minutes); (3) when Camera Setup closes, the installer
  removes the patch and puts Camera Setup's stock files back.
- Before a flash: battery charged, mains or other constant external power in (power loss mid-flash can brick it), SD card out, USB cable straight to the PC (no hub), camera on.
- If step 3 was skipped (installer window closed early, PC restart), Camera Setup stays patched. Removing the patch
  only changes files on the PC; the camera keeps the firmware it has. Only a Revert flash puts stock 2.1 on it.
- With updater patch v3, Camera Setup reports success after a completely written flash and "Update Failed" only
  when the USB transfer fails (v3 confirmed on real Install and Revert flashes, 2026-12-23).

## Capabilities and Constraints
- One PowerShell script, WinForms + System.Drawing only; no extra files, downloads or installers. Self-elevates
  (UAC). Opens Camera Setup unelevated via Explorer and polls every 2 s for it to close.
- Test switches: -NoGui -NoLaunch -Action -CamDir -DataDir, -Snapshot <png> renders the window to a picture.
- Actions: Install HDMI menu (flash mod), Revert camera to stock firmware 2.1 (flash stock), remove a leftover
  patch (PC only, ask first), Close.
- States: Camera Setup missing, other Camera Setup version, ready, leftover patch, Camera Setup open (must close
  first), waiting for the flash, done, error.
- English only for now.

## Brand Commitments
- Name: "BMPCC OG HDMI Menu". Unofficial: never imply Blackmagic Design made, supports or approved it.
- Say "HDMI" to users; "SDI" appears only as a firmware code name.
- Plain, calm, exact wording; risks stated honestly (own risk, not supported by Blackmagic).
- No Blackmagic logos or trade dress.

## Evidence on Hand
- Tested on one camera (the author's), Windows 11, Camera Setup 10.2. Recovery to stock over USB done twice.
- Mac installer untested on a real Mac. No user testimonials or download numbers exist; none may be invented.

## Product Principles
1. The user always knows what is happening to the PC and what is happening to the camera, separately.
2. Nothing irreversible without a clear checklist and an explicit OK.
3. The way back is always one click and always visible.
4. Every claim on screen is true and checkable (hashes, logs, backups).

## Accessibility & Inclusion
Readable at Windows' default and scaled DPI; keyboard operable; no meaning carried by colour alone.
