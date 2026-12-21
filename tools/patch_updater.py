"""Make a patched copy of the installed Camera Setup 10.2's LegacyCameraPlugin.dll that offers "Update" for the
Pocket OG even though the mod firmware reports the stock version. The original file is never changed;
installing the copy is a manual step.

Why: for the Pocket (USB id bd73, CameraFX2USBDevice) the updater treats the camera as up to date when it
reports byte 0x1d + build word 0xe02ad2ca (CameraFX2USBDevice::firmwareIsCurrent, FUN_180009060, vtable +0x48).
The menu firmware keeps that word, so without a patch the button never appears. This updater was traced to
never check or send the section checksum (+0x14), see TECHNICAL.md "Updater patch".

Patch v2 (2 places, firmwareIsCurrent itself stays stock):
  1. VisibleUSBCamera::firmwareUpdateAvailable (VA 0x180011a90): at 0x180011aae  75 07 (jne) -> 90 90 (nop nop),
     so it answers "update available" whenever a camera is connected -> Update is offered.
  2. CameraFirmwareUpdate::onDeviceReady (VA 0x1800167f0), the check after the flash: 0x180016803..0x180016840
     rewritten to ask the camera's firmwareIsCurrent() directly instead of firmwareUpdateAvailable().
     Firmware current -> set the camera clock + "success" (status 2), as stock does.
     Not current, or no camera -> "Update Failed" (status 3).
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
OUT_SHA = "3f981c3bb1dc7de53faf566f33e3cfce7bd64a3e943b4a1ed0dde61a98231216"
H = bytes.fromhex
# (file offset, stock bytes, new bytes). File offset = VA - 0x180001000 + 0x400 (.text).
EDITS = [
    (0x10EAE, H("7507"), H("9090")),
    (0x15C03,
     H("488b4b20488b01ff505884c0751c488b4b20e8c6bcffff488b4b18ba020000004883c4205be993040000"
       "488b4b18ba030000004883c4205be980040000"),
     H("488b4b20"      # mov rcx,[rbx+0x20]      camera
       "488b4910"      # mov rcx,[rcx+0x10]      its USB device
       "4885c9741a"    # test rcx,rcx; je fail
       "488b01ff5048"  # call device->firmwareIsCurrent()
       "84c07410"      # test al,al; je fail
       "488b4b20"      # mov rcx,[rbx+0x20]
       "e8bdbcffff"    # call VisibleUSBCamera::setTimeOnDevice
       "ba02000000"    # mov edx,2               success
       "eb05"          # jmp out
       "ba03000000"    # fail: mov edx,3         "Update Failed"
       "488b4b18"      # out: mov rcx,[rbx+0x18] dialog
       "4883c4205b"    # add rsp,0x20; pop rbx
       "e983040000"    # jmp FirmwareUpdateDialog::setStatus
       "cccccc")),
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
