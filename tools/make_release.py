"""Build the two download zips for a GitHub release:
    dist/BMPCC-HDMI-Menu-Windows.zip   Install HDMI Menu.exe + .bat + files/installer.ps1 + files/bd73_21_HDMIMENU.bin
    dist/BMPCC-HDMI-Menu-Mac.zip       Install HDMI Menu.command (executable) + files/bd73_21_HDMIMENU.bin
Usage: python tools/make_release.py
"""
import hashlib
import os
import zipfile

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
FW = os.path.join(ROOT, "firmware", "bd73_21_HDMIMENU.bin")
FW_SHA = "4d09ee4b677aeec810e2fe95955ece68642f0e24bd093b3f2eb4f4c74446e85c"
DIST = os.path.join(ROOT, "dist")


def add(z, src, arc, mode=0o644, crlf=None):
    data = open(src, "rb").read()
    if crlf is True:
        data = data.replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
    elif crlf is False:
        data = data.replace(b"\r\n", b"\n")
    info = zipfile.ZipInfo(arc, date_time=(2026, 12, 21, 0, 0, 0))
    info.compress_type = zipfile.ZIP_DEFLATED
    info.create_system = 3                      # Unix, so macOS keeps the mode bits
    info.external_attr = (0o100000 | mode) << 16
    z.writestr(info, data)


def main():
    if hashlib.sha256(open(FW, "rb").read()).hexdigest() != FW_SHA:
        raise SystemExit("firmware/bd73_21_HDMIMENU.bin has the wrong hash")
    os.makedirs(DIST, exist_ok=True)
    win = os.path.join(DIST, "BMPCC-HDMI-Menu-Windows.zip")
    with zipfile.ZipFile(win, "w") as z:
        d = "BMPCC-HDMI-Menu-Windows/"
        add(z, os.path.join(ROOT, "installer", "windows", "Install HDMI Menu.exe"), d + "Install HDMI Menu.exe", 0o755)
        add(z, os.path.join(ROOT, "installer", "windows", "Install HDMI Menu.bat"), d + "Install HDMI Menu.bat", crlf=True)
        add(z, os.path.join(ROOT, "installer", "windows", "files", "installer.ps1"), d + "files/installer.ps1", crlf=True)
        add(z, os.path.join(ROOT, "installer", "windows", "READ ME.txt"), d + "READ ME.txt", crlf=True)
        add(z, FW, d + "files/bd73_21_HDMIMENU.bin")
    mac = os.path.join(DIST, "BMPCC-HDMI-Menu-Mac.zip")
    with zipfile.ZipFile(mac, "w") as z:
        d = "BMPCC-HDMI-Menu-Mac/"
        add(z, os.path.join(ROOT, "installer", "mac", "Install HDMI Menu.command"), d + "Install HDMI Menu.command", 0o755, crlf=False)
        add(z, os.path.join(ROOT, "installer", "mac", "READ ME.txt"), d + "READ ME.txt", crlf=False)
        add(z, FW, d + "files/bd73_21_HDMIMENU.bin")
    for p in (win, mac):
        print("%s  %s" % (hashlib.sha256(open(p, "rb").read()).hexdigest(), os.path.basename(p)))


if __name__ == "__main__":
    main()
