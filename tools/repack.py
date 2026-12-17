"""Unpack / repack the BMPCC OG update container (data-bd73.bin).

Layout (all big-endian), see TECHNICAL.md "Update file layout":
  0x00  32 B  SHA-256(key20 || file[32:]); key20 = 20 bytes in LegacyCameraPlugin.dll at VA 0x1800f1798
  then sections: 48-byte header + zlib stream (level 9, memLevel 8 reproduces Blackmagic's bytes)
    +0x08 total length incl. header, +0x0C header size, +0x0E flags (1 = zlib), +0x10 raw size,
    +0x14 section checksum: algorithm unknown; the updater never checks it and never sends it to the
    camera (it sends only region, offset, size and the decompressed bytes), so repack keeps the
    base file's value unless --checksum is given.

Usage
  python repack.py selftest                        rebuild stock and HSFIX byte-for-byte (needs work/HSFIX.bin from the SD-fix project)
  python repack.py info <container>
  python repack.py unpack <container> <outdir>     writes s0.bin, s1.bin ... (raw section data)
  python repack.py pack <base container> <out> <idx>=<raw.bin> [...] [--checksum idx=hex]
"""
import hashlib
import os
import struct
import sys
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
WORK = os.path.join(HERE, "..", "work")
DLL = os.path.join(WORK, "LegacyCameraPlugin.dll")
DLL_INSTALLED = r"C:\Program Files (x86)\Blackmagic Design\Blackmagic Camera Setup\AdminUtility\PlugIns\Cameras\LegacyCameraPlugin.dll"
KEY_VA = 0x1800F1798


def load_key():
    """Read the 20-byte key from the updater DLL by mapping VA -> file offset through the PE section table."""
    path = DLL if os.path.exists(DLL) else DLL_INSTALLED
    d = open(path, "rb").read()
    pe = struct.unpack_from("<I", d, 0x3C)[0]
    nsec = struct.unpack_from("<H", d, pe + 6)[0]
    optsz = struct.unpack_from("<H", d, pe + 20)[0]
    base = struct.unpack_from("<Q", d, pe + 24 + 24)[0]
    rva = KEY_VA - base
    for i in range(nsec):
        s = pe + 24 + optsz + 40 * i
        vsz, va, rsz, raw = struct.unpack_from("<IIII", d, s + 8)
        if va <= rva < va + max(vsz, rsz):
            off = raw + rva - va
            return d[off:off + 20]
    raise SystemExit("key VA not found in " + path)


def parse(buf):
    """Return (sha, [section dicts]) and check what the updater checks (header parse 0x180028e60)."""
    secs = []
    o = 32
    while o < len(buf):
        h = buf[o:o + 48]
        magic, ver, f04, total, hsz, flags, f0f, rawsz, ck = struct.unpack(">HHIIHBBII", h[:24])
        assert magic == 0xBDBD and hsz >= 0x30 and total > hsz and flags < 2, "bad header at 0x%x" % o
        assert rawsz >= 0 and o + total <= len(buf), "section overruns file at 0x%x" % o
        comp = buf[o + hsz:o + total]
        raw = zlib.decompress(comp) if flags == 1 else comp
        assert len(raw) == rawsz, "raw size mismatch at 0x%x" % o
        secs.append(dict(off=o, hdr=h, f04=f04, flags=flags, rawsz=rawsz, ck=ck, comp=comp, raw=raw, hsz=hsz))
        o += total
    assert o == len(buf), "trailing bytes"
    return buf[:32], secs


def digest(key, body):
    return hashlib.sha256(key + body).digest()


def build(base, replace=None, checksums=None):
    """Rebuild a container from base, replacing raw section data by index. Returns bytes."""
    replace = replace or {}
    checksums = checksums or {}
    _, secs = parse(base)
    body = bytearray()
    for i, s in enumerate(secs):
        raw = replace.get(i, s["raw"])
        if s["flags"] == 1:
            co = zlib.compressobj(9, zlib.DEFLATED, 15, 8, 0)
            comp = co.compress(raw) + co.flush()
        else:
            comp = raw
        h = bytearray(s["hdr"])
        struct.pack_into(">I", h, 0x08, s["hsz"] + len(comp))
        struct.pack_into(">I", h, 0x10, len(raw))
        struct.pack_into(">I", h, 0x14, checksums.get(i, s["ck"]))
        body += h + comp
    return digest(load_key(), bytes(body)) + bytes(body)


def verify(buf):
    """Updater-side checks: header SHA-256, section headers, inflate and raw size."""
    sha, secs = parse(buf)
    assert sha == digest(load_key(), buf[32:]), "SHA-256 header mismatch"
    return secs


def info(path):
    buf = open(path, "rb").read()
    secs = verify(buf)
    print("%s: %d B, sha256 %s, header SHA ok" % (path, len(buf), hashlib.sha256(buf).hexdigest()))
    for i, s in enumerate(secs):
        print("  s%d @0x%x comp %d raw %d f04 %08x ck %08x" % (i, s["off"], len(s["comp"]), s["rawsz"], s["f04"], s["ck"]))


def selftest():
    stock = open(os.path.join(WORK, "stock-data-bd73.bin"), "rb").read()
    hs = open(os.path.join(WORK, "HSFIX.bin"), "rb").read()
    verify(stock)
    verify(hs)
    assert build(stock) == stock, "stock rebuild differs"
    print("stock rebuild: byte-identical")
    _, hsecs = parse(hs)
    out = build(stock, {1: hsecs[1]["raw"]}, {1: hsecs[1]["ck"]})
    assert out == hs, "HSFIX rebuild differs"
    print("HSFIX rebuild from stock + HSFIX raw s1 (+ its checksum word): byte-identical")
    out2 = build(stock, {1: hsecs[1]["raw"]})
    d = [i for i in range(len(out2)) if out2[i] != hs[i]]
    ck_at = hsecs[1]["off"] + 0x14
    assert all(i < 32 or ck_at <= i < ck_at + 4 for i in d)
    print("HSFIX rebuild keeping stock checksum word: differs only in the file SHA and s1 +0x14 (%d bytes)" % len(d))
    print("SELFTEST PASS")


def main(a):
    if not a or a[0] in ("-h", "--help"):
        sys.exit(__doc__)
    if a[0] == "selftest":
        selftest()
    elif a[0] == "info":
        info(a[1])
    elif a[0] == "unpack":
        _, secs = parse(open(a[1], "rb").read())
        os.makedirs(a[2], exist_ok=True)
        for i, s in enumerate(secs):
            open(os.path.join(a[2], "s%d.bin" % i), "wb").write(s["raw"])
            print("s%d.bin %d B" % (i, len(s["raw"])))
    elif a[0] == "pack":
        base = open(a[1], "rb").read()
        rep, cks = {}, {}
        args = iter(a[3:])
        for x in args:
            if x == "--checksum":
                k, v = next(args).split("=", 1)
                cks[int(k)] = int(v, 16)
            else:
                k, v = x.split("=", 1)
                rep[int(k)] = open(v, "rb").read()
        out = build(base, rep, cks)
        verify(out)
        open(a[2], "wb").write(out)
        info(a[2])
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
