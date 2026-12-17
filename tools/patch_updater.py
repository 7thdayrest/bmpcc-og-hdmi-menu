"""Make a patched copy of the installed Camera Setup's LegacyCameraPlugin.dll that always offers "Update" for
the Pocket OG. The original file is never changed; installing the copy is a manual step.

Why: for the Pocket (USB id bd73, CameraFX2USBDevice) the updater treats the camera as up to date when it
reports byte 0x1d + build word 0xe02ad2ca (FUN_180009060, CameraFX2USBDevice vtable +0x48). The menu firmware
keeps that word, so without this patch the button never appears. This updater (unlike unknown older ones) was
traced to never check or send the section checksum (+0x14), see TECHNICAL.md "Updater patch".

Patch: VA 0x180009060  40 57 48 83 ec 20 (push rdi; sub rsp,0x20) -> 31 c0 c3 (xor eax,eax; ret) + 3 x nop
Side effect: after a flash the updater still thinks an update is due, so it may say "failed" at the end.

Usage: python patch_updater.py [in.dll] [out.dll]
  default in  = work/LegacyCameraPlugin.dll (copy of the installed file)
  default out = work/LegacyCameraPlugin.patched.dll
"""
import hashlib
import os
import struct
import sys

W = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "work")
ORIG_SHA = "73a3ea555395bc1cccee983a0dc0d964edfa4da4c50c32c2e58b992094ad69c8"
VA = 0x180009060
OLD = bytes.fromhex("4057" "4883ec20")
NEW = bytes.fromhex("31c0c3" "909090")


def file_offset(d, va):
    pe = struct.unpack_from("<I", d, 0x3C)[0]
    nsec = struct.unpack_from("<H", d, pe + 6)[0]
    optsz = struct.unpack_from("<H", d, pe + 20)[0]
    rva = va - struct.unpack_from("<Q", d, pe + 24 + 24)[0]
    for i in range(nsec):
        s = pe + 24 + optsz + 40 * i
        vsz, sva, rsz, raw = struct.unpack_from("<IIII", d, s + 8)
        if sva <= rva < sva + rsz:
            return raw + rva - sva
    raise SystemExit("VA not in file")


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else os.path.join(W, "LegacyCameraPlugin.dll")
    dst = sys.argv[2] if len(sys.argv) > 2 else os.path.join(W, "LegacyCameraPlugin.patched.dll")
    d = bytearray(open(src, "rb").read())
    h = hashlib.sha256(d).hexdigest()
    off = file_offset(d, VA)
    if h != ORIG_SHA or d[off:off + len(OLD)] != OLD:
        sys.exit("%s is not the expected LegacyCameraPlugin.dll (sha256 %s). Refusing." % (src, h))
    d[off:off + len(NEW)] = NEW
    open(dst, "wb").write(d)
    print("patched file offset %#x; wrote %s sha256 %s" % (off, dst, hashlib.sha256(d).hexdigest()))


if __name__ == "__main__":
    main()
