"""NOTE: the released build is tools/fullscreen_patch.py (v3), which imports shared constants and helpers from this
file. Running this file builds the first 1x design (did not boot; kept for reference only, do not flash).

Show the settings menu on HDMI while it is open (approved plan, 2026-12-16).

Behaviour of the patched app:
  * A "menu" is open when the UI controller's current LCD display index is one of
    0 keyboard, 5 camera, 6 audio, 7 recorder, 8 display, 9/10 erase disk, 11 metadata
    (UIControllerGodzilla *0x4889b4d0, index at +0xc4; see TECHNICAL.md).
  * While a menu is open: the stock HDMI widgets are not drawn, both HDMI overlay buffers are cleared once,
    the HDMI palette is the LCD palette converted to HDMI format, overlay channel 3 is forced on
    (even if the HDMI overlay setting is off), and every LCD present copies the LCD frame 1x (800x480)
    into the HDMI back buffer at (560,300).
  * When the menu closes: stock HDMI palette back, both buffers cleared, every SDI widget cache set to -1
    (stock invalidate value, 4880d1a0) so all widgets redraw, SDIDisplay+0x3c = -1 so the stock draw
    re-applies the user's overlay setting, then the stock SDIDisplay::draw runs in the same frame.
  * At all other times the stock code runs unchanged.

Frame order (UIControllerGodzilla render 4883a750): SDI draw -> LCD draw -> LCD present -> SDI present.
Hook 1 (SDIDisplay::draw) decides open/close; hook 2 (LCD present) copies into the HDMI buffer that the
SDI present right after it shows (SDIController+0x14).

Patch sites (all checked against stock bytes before writing):
  0x4887d774  LCDController vtable, present (this = controller)      -> cave entry
  0x4887d7a4  GraphicsDevice-in-LCDController vtable, present thunk  -> cave entry_iface
  0x4887f1c8  SDIDisplay vtable slot 6 (draw, 48828370)              -> cave sdi_draw
  cave        0x4889bdc0.. (gap between .sdata and .bss, < 0x4889c000), loaded by growing PH3 filesz.
              Its file bytes replace .shstrtab and the section header table (not needed to load),
              so the ELF keeps its size and section 1 keeps its layout. First word = state flag (0 at load).

Usage: python menu_patch.py   -> work/app_menu.elf (ELF only), work/s1_menu.bin, work/menu.lst, work/emu_*.bin
Input: work/s1.bin (12-byte prefix + ELF + asset blob; work/app.elf is that minus the prefix).
(The earlier wrong design, LCD mirror whenever the overlay is on, built work/app_mirror.elf / s1_mirror.bin, now in old/work/.)
"""
import struct, sys, os
sys.path.insert(0, os.path.dirname(__file__))
from mbasm import Asm

W = os.path.join(os.path.dirname(__file__), '..', 'work')
CAVE = 0x4889bdc0
CAVE_END = 0x4889c000          # .bss starts here (cleared by crt0)
MENU_IDX = (0, 5, 6, 7, 8, 9, 10, 11)
MENU_MASK = sum(1 << i for i in MENU_IDX)
ORG_X, ORG_Y = 560, 300        # 800x480 centred in 1920x1080

# ---- palette conversion: LCD ARGB8888 -> HDMI 2:10:10:10 (0 | Y | Cb | Cr), BT.709 ----
# Scale fitted to the stock HDMI palette: white Y = 878, neutral chroma = 511, chroma span 896.
YS, CS, C0 = 878.0, 896.0, 511.5
FB = 13                        # fixed-point fraction bits: every multiplier fits a 16-bit signed immediate
def k(x): return int(round(x * (1 << FB) / 255.0))
KYR, KYG, KYB = k(0.2126 * YS), k(0.7152 * YS), k(0.0722 * YS)
KB = CS / 1.8556; KR = CS / 1.5748
KBR, KBG, KBB = k(0.2126 * KB), k(0.7152 * KB), k(0.9278 * KB)   # Cb = C0 + B*KBB - R*KBR - G*KBG
KRR, KRG, KRB = k(0.7874 * KR), k(0.7152 * KR), k(0.0722 * KR)   # Cr = C0 + R*KRR - G*KRG - B*KRB
C0F = int(C0 * (1 << FB))
assert all(-0x8000 <= v <= 0x7fff for v in (KYR, KYG, KYB, KBR, KBG, KBB, KRR, KRG, KRB))

def ref_convert(argb):
    """Python model of the assembly conversion (for checking)."""
    r, g, b = (argb >> 16) & 255, (argb >> 8) & 255, argb & 255
    y = (r * KYR + g * KYG + b * KYB + (1 << (FB - 1))) >> FB
    cb = (C0F + b * KBB - r * KBR - g * KBG) >> FB
    cr = (C0F + r * KRR - g * KRG - b * KRB) >> FB
    return (y << 20) | (cb << 10) | cr

SRC = r'''
.equ LCD_PRESENT, 0x48807ef0
.equ SDI_DRAW,    0x48828370     ; stock SDIDisplay::draw(this, buffer index)
.equ SDI_CLEAR,   0x48828b74     ; stock: memset both HDMI buffers to 0 (r5 = SDIController)
.equ CHAN_SET,    0x487a7378     ; (hw, channel, enable, mode)
.equ SDI_PALETTE, 0x48828b38     ; stock: (SDIController, palette, size) -> memcpy into HDMI palette RAM
.equ MEMSET,      0x487a579c
.equ PAL_RAM,     0xc4408000
.equ SDI_PTR,     0x4889b4f4     ; SDIController*
; globals as offsets from the cave start (= flag), held in r20 inside sdi_draw
.equ O_UI,        %(O_UI)d       ; 0x4889b4d0 UIControllerGodzilla*
.equ O_SDI,       %(O_SDI)d      ; 0x4889b4f4 SDIController*
.equ O_OVL,       %(O_OVL)d      ; 0x4889c574 overlay setting of channel 3 (bit0 on, bit1 mode) = 487a3ea4(.., 3)
.equ O_AVAIL,     %(O_AVAIL)d    ; 0x4889c55c u16, bit 3 = channel 3 usable                = 487a3fb4(.., 3)
.equ O_LCDPAL,    %(O_LCDPAL)d   ; 0x4889e21c LCD palette (256 x ARGB)
.equ O_HDMIPAL,   %(O_HDMIPAL)d  ; 0x4889e218 stock HDMI palette
.equ MENU_MASK,   %(MASK)d
.equ OFS_ORIGIN,  %(ORIGIN)d

flag:                            ; 1 while the menu is shown on HDMI (0 at load)
    .word 0

; ---- hook 1: SDIDisplay::draw(r5 = SDIDisplay, r6 = buffer index) ----
; Only caller: the UI controller's render tick (4883a750), so *UI_PTR is valid here.
sdi_draw:
    addik  r1, r1, -40
    swi    r15, r1, 0
    swi    r19, r1, 28
    swi    r20, r1, 32
    swi    r6, r1, 36            ; buffer index, for the stock draw
    addk   r19, r5, r0
    addik  r20, r0, flag_addr
    lwi    r4, r20, O_UI
    lwi    r4, r4, 0xc4          ; current LCD display index (0..11)
    addik  r5, r0, MENU_MASK
    bsrl   r5, r5, r4
    andi   r3, r5, 1             ; r3 = a menu is open
    lwi    r4, r20, 0            ; flag = menu shown on HDMI
    xor    r4, r4, r3
    beqi   r4, same

    ; ---- menu opened or closed: both start from cleared HDMI buffers ----
    swi    r3, r20, 0
    brlid  r15, SDI_CLEAR
    lwi    r5, r20, O_SDI
    lwi    r3, r20, 0
    beqi   r3, just_closed

    ; ---- menu just opened ----
    lhui   r3, r20, O_AVAIL
    andi   r3, r3, 8
    beqi   r3, pal_setup         ; channel not usable: stock would not enable it either
    lwi    r8, r20, O_OVL
    bsrli  r8, r8, 1
    andi   r8, r8, 1             ; keep the user's mode bit
    lwi    r5, r19, 0x38         ; hw abstraction
    addik  r6, r0, 3
    brlid  r15, CHAN_SET
    addik  r7, r0, 1             ; force the overlay channel on
pal_setup:
    ; HDMI palette = LCD palette converted to 2:10:10:10 Y/Cb/Cr
    lwi    r6, r20, O_LCDPAL
    lwi    r9, r20, O_HDMIPAL
    lwi    r9, r9, 0             ; stock HDMI entry 0, used for transparent LCD entries
    addik  r7, r0, PAL_RAM
    addik  r19, r0, %(C0F)d      ; chroma offset (r19 not needed any more on this path)
    addik  r8, r0, 256
pal:
    lbui   r3, r6, 0             ; A (entries are big-endian A R G B)
    lbui   r10, r6, 1            ; R
    lbui   r11, r6, 2            ; G
    lbui   r12, r6, 3            ; B
    muli   r4, r10, %(KYR)d
    muli   r18, r11, %(KYG)d
    addk   r4, r4, r18
    muli   r18, r12, %(KYB)d
    addk   r4, r4, r18
    addik  r4, r4, %(HALF)d
    bsrli  r4, r4, %(FB)d        ; Y
    bslli  r4, r4, 20
    muli   r5, r12, %(KBB)d
    muli   r18, r10, %(KBR)d
    rsubk  r5, r18, r5
    muli   r18, r11, %(KBG)d
    rsubk  r5, r18, r5
    addk   r5, r5, r19
    bsrli  r5, r5, %(FB)d        ; Cb
    bslli  r5, r5, 10
    or     r4, r4, r5
    muli   r5, r10, %(KRR)d
    muli   r18, r11, %(KRG)d
    rsubk  r5, r18, r5
    muli   r18, r12, %(KRB)d
    rsubk  r5, r18, r5
    addk   r5, r5, r19
    bsrli  r5, r5, %(FB)d        ; Cr
    or     r4, r4, r5
    addik  r3, r3, -128
    bgei   r3, pal_st            ; alpha >= 128: opaque
    addk   r4, r9, r0            ; else transparent
pal_st:
    swi    r4, r7, 0
    addik  r6, r6, 4
    addik  r8, r8, -1
    bneid  r8, pal
    addik  r7, r7, 4
done:
    lwi    r15, r1, 0
    lwi    r19, r1, 28
    lwi    r20, r1, 32
    rtsd   r15, 8
    addik  r1, r1, 40

just_closed:
    ; ---- menu just closed: put the stock HDMI overlay back ----
    lwi    r5, r20, O_SDI
    lwi    r6, r20, O_HDMIPAL
    brlid  r15, SDI_PALETTE      ; stock HDMI palette into palette RAM (as at boot, 48828bdc)
    addik  r7, r0, 0x400
    lwi    r5, r19, 0x34         ; widget caches: 2 words per widget (one per buffer)
    addik  r6, r0, 0xff
    lwi    r7, r19, 0x1c         ; widget count
    brlid  r15, MEMSET           ; -1 everywhere = redraw every widget in both buffers
    bslli  r7, r7, 3
    addik  r3, r0, -1            ; (r3 = -1 also makes the test below fall through to the stock draw)
    swi    r3, r19, 0x3c         ; stock draw re-applies the overlay setting (channel 3 on/off, mode)
same:                            ; r3 = 1 menu still open, 0 no menu
    bgti   r3, done              ; menu still open: stock widgets stay off
stock:
    addk   r5, r19, r0
    lwi    r6, r1, 36
    lwi    r15, r1, 0
    lwi    r19, r1, 28
    lwi    r20, r1, 32
    brid   SDI_DRAW
    addik  r1, r1, 40

; ---- hook 2: LCD present. r5 = controller (entry) or controller + 8 (entry_iface) ----
entry_iface:
    addik  r5, r5, -8
entry:
    addik  r1, r1, -32
    swi    r15, r1, 0
    swi    r19, r1, 28
    brlid  r15, LCD_PRESENT      ; stock present first (r5 still = controller)
    addk   r19, r5, r0
    lwi    r3, r0, flag_addr
    beqi   r3, out
    lwi    r3, r0, SDI_PTR       ; flag = 1 implies it exists

    ; ---- 1x copy, un-transposing: HDMI(560+x, 300+y) <- LCD[x*480 + y] ----
    lwi    r5, r19, 0x34         ; LCD front buffer = frame just drawn (480 x 800 stored)
    lwi    r6, r3, 0x14          ; HDMI back buffer, shown by the SDI present that follows
    addik  r6, r6, OFS_ORIGIN
    addik  r8, r0, 800           ; UI columns
col:
    addk   r7, r6, r0
    addik  r9, r0, 120           ; 480 UI rows, 4 per word
px:
    lwi    r3, r5, 0             ; UI rows y..y+3 of column x (big-endian: first byte = row y)
    addik  r5, r5, 4
    sbi    r3, r7, 5760
    bsrli  r4, r3, 8
    sbi    r4, r7, 3840
    bsrli  r4, r3, 16
    sbi    r4, r7, 1920
    bsrli  r4, r3, 24
    sbi    r4, r7, 0
    addik  r9, r9, -1
    bneid  r9, px
    addik  r7, r7, 7680
    addik  r8, r8, -1
    bneid  r8, col
    addik  r6, r6, 1
out:
    lwi    r15, r1, 0
    lwi    r19, r1, 28
    rtsd   r15, 8
    addik  r1, r1, 32
'''


def main():
    o = lambda va: va - CAVE
    src = SRC % dict(KYR=KYR, KYG=KYG, KYB=KYB, KBR=KBR, KBG=KBG, KBB=KBB,
                     KRR=KRR, KRG=KRG, KRB=KRB, C0F=C0F, FB=FB, HALF=1 << (FB - 1),
                     MASK=MENU_MASK, ORIGIN=ORG_Y * 1920 + ORG_X,
                     O_UI=o(0x4889b4d0), O_SDI=o(0x4889b4f4), O_OVL=o(0x4889c574),
                     O_AVAIL=o(0x4889c55c), O_LCDPAL=o(0x4889e21c), O_HDMIPAL=o(0x4889e218))
    a = Asm(CAVE)
    a.equ['flag_addr'] = CAVE                 # absolute address of the flag word
    code = a.assemble(src)
    L = a.labels
    assert L['flag'] == CAVE
    assert CAVE + len(code) <= CAVE_END, 'cave overflow: %d bytes' % len(code)

    s1 = open(os.path.join(W, 's1.bin'), 'rb').read()
    pre = s1[:12]; size0, = struct.unpack('<I', pre[4:8])   # ELF size; the asset blob follows it
    e = bytearray(s1[12:12 + size0])
    shoff, = struct.unpack('>I', e[32:36]); shent, shnum = struct.unpack('>HH', e[46:50])
    assert shoff + shent * shnum == size0, 'section headers are not the end of the ELF'
    phoff, = struct.unpack('>I', e[28:32]); phnum, = struct.unpack('>H', e[44:46])
    ph = [list(struct.unpack('>8I', e[phoff + 32 * i: phoff + 32 * i + 32])) for i in range(phnum)]

    def foff(va):
        for p in ph:
            if p[0] == 1 and p[2] <= va < p[2] + p[4]: return p[1] + va - p[2]
        raise ValueError('va %08x not in file' % va)

    def patch32(va, old, new):
        o = foff(va); cur, = struct.unpack('>I', e[o:o + 4])
        assert cur == old, '%08x: found %08x, expected %08x' % (va, cur, old)
        e[o:o + 4] = struct.pack('>I', new)

    patch32(0x4887d774, 0x48807ef0, L['entry'])
    patch32(0x4887d7a4, 0x48807ee8, L['entry_iface'])
    patch32(0x4887f1c8, 0x48828370, L['sdi_draw'])

    # PH3 (.ctors .. .sdata): grow filesz to cover the cave
    p3 = ph[3]
    assert p3[2] == 0x4889b51c and p3[4] == 0x8a0, p3
    fstart = p3[1] + p3[4]                    # first byte after PH3 file data (= .shstrtab)
    assert fstart <= shoff and fstart == 0xfddbc
    cave_off = p3[1] + (CAVE - p3[2])
    new_end = cave_off + len(code)
    assert new_end <= size0, 'not enough room at end of ELF'
    e[fstart:size0] = bytes(size0 - fstart)   # drop .shstrtab + section headers
    e[cave_off:new_end] = code
    p3[4] = CAVE + len(code) - p3[2]
    e[phoff + 32 * 3: phoff + 32 * 4] = struct.pack('>8I', *p3)
    e[32:36] = struct.pack('>I', 0)           # e_shoff
    e[48:52] = struct.pack('>HH', 0, 0)       # e_shnum, e_shstrndx
    assert len(e) == size0

    open(os.path.join(W, 'app_menu.elf'), 'wb').write(e)           # ELF only (for Ghidra)
    open(os.path.join(W, 's1_menu.bin'), 'wb').write(pre + bytes(e) + s1[12 + size0:])
    with open(os.path.join(W, 'menu.lst'), 'w') as f:
        f.write('\n'.join(a.listing) + '\n')
    print('cave %08x..%08x (%d bytes, %d free)' % (CAVE, CAVE + len(code), len(code), CAVE_END - CAVE - len(code)))
    print('  sdi_draw %08x  entry %08x  entry_iface %08x' % (L['sdi_draw'], L['entry'], L['entry_iface']))
    print('PH3 filesz -> %#x; ELF size unchanged (%d)' % (p3[4], size0))
    return L


def emu_data():
    """Write work/emu_*.bin used by ghidra_scripts/MenuEmu.java (en pack palettes + expected result)."""
    d = open(os.path.join(W, 'pack_en.bin'), 'rb').read()
    L = struct.unpack('>256I', d[:0x400]); H = struct.unpack('>256I', d[0x400:0x800])
    exp = [(H[0] if (v >> 24) < 128 else ref_convert(v)) for v in L]
    open(os.path.join(W, 'emu_expected_pal.bin'), 'wb').write(struct.pack('>256I', *exp))
    open(os.path.join(W, 'emu_lcdpal.bin'), 'wb').write(d[:0x400])
    open(os.path.join(W, 'emu_hdmipal.bin'), 'wb').write(d[0x400:0x800])
    assert ref_convert(0xffffffff) == H[2] and ref_convert(0xff000000) == H[0], 'scale no longer matches stock'


if __name__ == '__main__':
    main()
    emu_data()
