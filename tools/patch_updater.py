"""Make a patched copy of the installed Camera Setup 10.2's LegacyCameraPlugin.dll that offers "Update" for the
Pocket OG even though the mod firmware reports the stock version. The original file is never changed;
installing the copy is a manual step.

Why: for the Pocket (USB id bd73, CameraFX2USBDevice) the updater treats the camera as up to date when it
reports byte 0x1d + build word 0xe02ad2ca (CameraFX2USBDevice::firmwareIsCurrent, FUN_180009060, vtable +0x48).
The menu firmware keeps that word, so without a patch the button never appears. This updater was traced to
never check or send the section checksum (+0x14), see TECHNICAL.md "Updater patch".

Patch v3 (2 places, 2 bytes each; firmwareIsCurrent itself stays stock):
  1. VisibleUSBCamera::firmwareUpdateAvailable (VA 0x180011a90): at 0x180011aae  75 07 (jne) -> 90 90 (nop nop),
     so it answers "update available" whenever a camera is connected -> Update is offered.
  2. CameraFirmwareUpdate::onDeviceReady (VA 0x1800167f0), the check after the flash: at 0x18001680f  75 1c (jne
     to "Update Failed") -> 90 90, so the end of a flash takes Camera Setup's own success path (set the camera
     clock + status 2). Real USB/write errors still show "Update Failed": they come from the flash path.
  v2 (output 3f981c3b...) asked the camera's firmwareIsCurrent() right after the flash instead. That reads live
  registers the camera's app writes only once it has started, and said "Update Failed" after a good flash.
  v1 (output c6f1248d...) changed firmwareIsCurrent itself, so the check after the flash always said "Update Failed".

Usage: python patch_updater.py [in.dll] [out.dll]
  default in  = work/LegacyCameraPlugin.dll (copy of the installed file)
  default out = work/LegacyCameraPlugin.patched.dll
"""
import hashlib
import os
import sys

W = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "work")
ORIG_SHA = "73a3ea555395bc1cccee983a0dc0d964edfa4da4c50c32c2e58b992094ad69c8"
OUT_SHA = "e565dc88f42b33e34467176f9c3761d92a0ea6a85656a544a38847a108542be5"
H = bytes.fromhex
# (file offset, stock bytes, new bytes). File offset = VA - 0x180001000 + 0x400 (.text).
EDITS = [
    (0x10EAE, H("7507"), H("9090")),   # firmwareUpdateAvailable: jne no-update -> nop nop
    (0x15C0F, H("751c"), H("9090")),   # onDeviceReady: jne "Update Failed" -> nop nop
]


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else os.path.join(W, "LegacyCameraPlugin.dll")
    dst = sys.argv[2] if len(sys.argv) > 2 else os.path.join(W, "LegacyCameraPlugin.patched.dll")
    d = bytearray(open(src, "rb").read())
    h = hashlib.sha256(d).hexdigest()
    if h != ORIG_SHA or any(d[o:o + len(old)] != old for o, old, new in EDITS):
        sys.exit("%s is not the expected LegacyCameraPlugin.dll (sha256 %s). Refusing." % (src, h))
    for o, old, new in EDITS:
        assert len(old) == len(new)
        d[o:o + len(new)] = new
    h = hashlib.sha256(d).hexdigest()
    if h != OUT_SHA:
        sys.exit("internal error: result sha256 %s, expected %s. Nothing written." % (h, OUT_SHA))
    open(dst, "wb").write(d)
    print("patched 2 places; wrote %s sha256 %s" % (dst, h))


if __name__ == "__main__":
    main()
