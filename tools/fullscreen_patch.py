"""HDMI menu patch v3: full-screen 2x, Dashboard included, HDMI presented from the LCD hook (author's notes, session 7).

Field test of the in-place build (inplace_patch.py, flashed as Stage B) showed: the menu reaches HDMI, but late
and unreliably, only for the settings screens, and small. Causes and changes:
  * The Dashboard (idx 4) is the MENU home screen, not live view (live view / playback = idx 1). Mask 0xfe1 -> 0xff1.
  * HDMI only showed a new picture when the UI ran a full render pass (its SDI present). Now the LCD present hook
    flips the HDMI buffer, copies, and presents HDMI itself, so every LCD update reaches HDMI at once.
  * SettingsControllerGodzilla (487a3668) re-applies the user's overlay setting to channel 3, switching our layer
    off when the setting is off. The LCD hook turns channel 3 back on while the menu is open.
  * User decision: the menu takes over the whole HDMI screen. 2x (1600x960 at (160,60)) on palette index 1
    (opaque black in every language pack; index 0 is transparent on HDMI).

Layout-preserving, like inplace_patch.py: only these bytes change (ELF headers, program headers, section
headers, file size and the s1 prefix stay identical to stock):
  PIECE_DRAW 0x487d1318..0x487d1440 (296 B, dead FAT32 FSInfo builder):  flag, shown, sync
  PIECE_COPY 0x4879f190..0x4879f3c4 (564 B, dead table pack + unpack pair 4879f190 / 4879f2ec):
                                                                        pal_conv, entry/entry_iface
  PIECE_SDI  0x487a6a9c..0x487a6b4c (176 B, dead 4:2:2 grey-fill routine, 0 refs):  sdi_draw
  vtable words: 0x4887d774 LCD present -> entry, 0x4887d7a4 GraphicsDevice present thunk -> entry_iface,
                0x4887f1c8 SDIDisplay draw -> sdi_draw

Outputs (work/): app_full.elf, s1_full.bin, full.lst
Usage: python fullscreen_patch.py
"""
import struct, sys, os
sys.path.insert(0, os.path.dirname(__file__))
from mbasm import Asm
from menu_patch import (W, FB, C0F, KYR, KYG, KYB, KBR, KBG, KBB, KRR, KRG, KRB, emu_data)

PIECE_DRAW, DRAW_END = 0x487d1318, 0x487d1440
PIECE_COPY, COPY_END = 0x4879f190, 0x4879f3c4
PIECE_SDI, SDI_END = 0x487a6a9c, 0x487a6b4c
GBASE = 0x4889c000
MENU_IDX = (0, 4, 5, 6, 7, 8, 9, 10, 11)   # Keyboard, Dashboard, 4 settings, erase prompt/executing, Metadata
MENU_MASK = sum(1 << i for i in MENU_IDX)  # 0xff1
SCALE_X0, SCALE_Y0 = 160, 60               # 1600x960 centred in 1920x1080
BG = 1                                     # LCD palette index 1 = opaque black in en/ja/zh
VTABLE = [(0x4887d774, 0x48807ef0, 'entry'),
          (0x4887d7a4, 0x48807ee8, 'entry_iface'),
          (0x4887f1c8, 0x48828370, 'sdi_draw')]

COMMON = r'''
.equ LCD_PRESENT, 0x48807ef0     ; stock LCDController present(this)
.equ SDI_DRAW,    0x48828370     ; stock SDIDisplay::draw(this, buffer index)
.equ SDI_CLEAR,   0x48828b74     ; stock: memset both HDMI buffers to 0 (r5 = SDIController)
.equ SDI_FLIP,    0x488289d0     ; stock: +0x18 ^= 1, +0x14 = buffer[+0x18] (r5 = SDIController), leaf
.equ SDI_PRESENT, 0x488289fc     ; stock: scanout register 0xC4408400 = +0x14 (r5 = SDIController)
.equ CHAN_SET,    0x487a7378     ; (hw, channel, enable, mode)
.equ SDI_PALETTE, 0x48828b38     ; stock: (SDIController, palette, size) -> HDMI palette RAM
.equ MEMSET,      0x487a579c     ; (dst, byte, n)
.equ PAL_RAM,     0xc4408000
.equ GBASE,       %(GBASE)d
; globals as 16-bit offsets from GBASE (held in r20)
.equ O_UI,        %(O_UI)d       ; 0x4889b4d0 UIControllerGodzilla* (0 / -1 = not created)
.equ O_SDI,       %(O_SDI)d      ; 0x4889b4f4 SDIController*
.equ O_OVL,       %(O_OVL)d      ; 0x4889c574 overlay setting of channel 3 (bit0 on, bit1 mode)
.equ O_AVAIL,     %(O_AVAIL)d    ; 0x4889c55c u16, bit 3 = channel 3 usable
.equ O_LCDPAL,    %(O_LCDPAL)d   ; 0x4889e21c LCD palette (256 x ARGB)
.equ O_HDMIPAL,   %(O_HDMIPAL)d  ; 0x4889e218 stock HDMI palette
.equ MENU_MASK,   %(MASK)d
.equ BG,          %(BG)d
.equ OFS_ORIGIN,  %(ORIGIN)d
'''

# ---- piece at PIECE_DRAW: state words + sync ----
SRC_DRAW = r'''
flag:                            ; 1 while the menu is shown on HDMI (0 at load)
    .word 0
shown:                           ; HDMI buffer this code presented last (0 at load)
    .word 0

; ---- sync: follow the LCD display; handle menu open / close. r20 = GBASE (caller sets it).
; Returns r3 = 1 menu open (shown on HDMI), 0 otherwise. Clobbers r3-r12, r18. Keeps r19, r20.
sync:
    addik  r1, r1, -32
    swi    r15, r1, 0
    swi    r19, r1, 28
    addk   r3, r0, r0            ; default: no menu
    lwi    r4, r20, O_UI
    beqi   r4, sync_out          ; UI controller not created yet (boot)
    addik  r5, r4, 1
    beqi   r5, sync_out          ; -1 = not created
    lwi    r19, r4, 0x9c         ; display 2 = SDIDisplay
    beqi   r19, sync_out
    lwi    r4, r4, 0xc4          ; current LCD display index
    rsubik r5, r4, 11
    blti   r5, sync_out          ; > 11: unknown, leave alone
    addik  r5, r0, MENU_MASK
    bsrl   r5, r5, r4
    andi   r3, r5, 1             ; r3 = a menu is open
    lwi    r4, r0, flag_addr
    xor    r4, r4, r3
    beqi   r4, sync_out          ; no change
    swi    r3, r0, flag_addr
    beqi   r3, closing

    ; ---- menu just opened: overlay channel on, menu palette, both HDMI buffers black ----
    lhui   r3, r20, O_AVAIL
    andi   r3, r3, 8
    beqi   r3, open_pal          ; channel not usable: stock would not enable it either
    lwi    r8, r20, O_OVL
    bsrli  r8, r8, 1
    andi   r8, r8, 1             ; keep the user's mode bit
    lwi    r5, r19, 0x38         ; hw abstraction
    addik  r6, r0, 3
    brlid  r15, CHAN_SET
    addik  r7, r0, 1
open_pal:
    brlid  r15, PAL_CONV         ; leaf, clobbers r19 (restored at sync_out)
    nop
    lwi    r3, r20, O_SDI
    lwi    r5, r3, 0x20
    addik  r6, r0, BG
    brlid  r15, MEMSET
    lwi    r7, r3, 0x28          ; buffer size
    lwi    r3, r20, O_SDI
    lwi    r5, r3, 0x24
    addik  r6, r0, BG
    brlid  r15, MEMSET
    lwi    r7, r3, 0x28
    brid   sync_out
    addik  r3, r0, 1             ; delay slot: menu open

closing:
    ; ---- menu just closed: put the stock HDMI overlay back (stock draw redraws it) ----
    brlid  r15, SDI_CLEAR
    lwi    r5, r20, O_SDI
    lwi    r5, r20, O_SDI
    lwi    r6, r20, O_HDMIPAL
    brlid  r15, SDI_PALETTE
    addik  r7, r0, 0x400
    lwi    r5, r19, 0x34         ; widget caches: 2 words per widget (one per buffer)
    addik  r6, r0, 0xff
    lwi    r7, r19, 0x1c         ; widget count
    brlid  r15, MEMSET           ; -1 everywhere = redraw every widget in both buffers
    bslli  r7, r7, 3
    addik  r3, r0, -1
    swi    r3, r19, 0x3c         ; stock draw re-applies the overlay setting (channel 3 on/off, mode)
    addk   r3, r0, r0
sync_out:
    lwi    r15, r1, 0
    lwi    r19, r1, 28
    rtsd   r15, 8
    addik  r1, r1, 32
'''

# ---- piece at PIECE_COPY: palette conversion + both hooks ----
SRC_COPY = r'''
; ---- pal_conv: HDMI palette RAM = LCD palette converted to 2:10:10:10 Y/Cb/Cr. r20 = GBASE. Leaf. ----
pal_conv:
    lwi    r6, r20, O_LCDPAL
    lwi    r9, r20, O_HDMIPAL
    lwi    r9, r9, 0             ; stock HDMI entry 0, used for transparent LCD entries
    addik  r7, r0, PAL_RAM
    addik  r19, r0, %(C0F)d      ; chroma offset (caller restores r19)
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
    rtsd   r15, 8
    nop

; ---- hook 2: LCD present. r5 = controller (entry) or controller + 8 (entry_iface) ----
entry_iface:
    addik  r5, r5, -8
entry:
    addik  r1, r1, -40
    swi    r15, r1, 0
    swi    r19, r1, 28
    swi    r20, r1, 32
    brlid  r15, LCD_PRESENT      ; stock present first (r5 still = controller)
    addk   r19, r5, r0
    addik  r20, r0, GBASE
    brlid  r15, SYNC
    nop
    beqi   r3, out

    ; ---- draw into an HDMI buffer that is not on screen ----
    lwi    r5, r20, O_SDI
    lwi    r3, r5, 0x14
    lwi    r4, r0, shown_addr
    xor    r4, r4, r3
    bnei   r4, chan              ; render pass already flipped to the hidden buffer
    brlid  r15, SDI_FLIP
    nop

    ; ---- overlay channel back on if the settings code switched it off ----
chan:
    lwi    r3, r20, O_UI
    lwi    r3, r3, 0x9c          ; SDIDisplay (sync checked it)
    lwi    r5, r3, 0x38          ; hw
    lbui   r4, r5, 0x82          ; channel 3 enable
    bnei   r4, copy
    lhui   r4, r20, O_AVAIL
    andi   r4, r4, 8
    beqi   r4, copy
    lwi    r8, r20, O_OVL
    bsrli  r8, r8, 1
    andi   r8, r8, 1
    addik  r6, r0, 3
    brlid  r15, CHAN_SET
    addik  r7, r0, 1

    ; ---- 2x copy, un-transposing: HDMI(160+2x+i, 60+2y+j) <- LCD[x*480 + y] ----
copy:
    lwi    r3, r20, O_SDI
    lwi    r5, r19, 0x34         ; LCD front buffer = frame just presented (480 x 800 stored)
    lwi    r6, r3, 0x14          ; hidden HDMI buffer
    addik  r6, r6, OFS_ORIGIN
    addik  r8, r0, 800           ; UI columns
col:
    addk   r7, r6, r0
    addik  r9, r0, 120           ; 480 UI rows, 4 per word
px:
    lwi    r3, r5, 0             ; UI rows y..y+3 of column x (big-endian: first byte = row y)
    addik  r5, r5, 4
    bsrli  r4, r3, 24
    muli   r4, r4, 257           ; pixel twice in a halfword
    shi    r4, r7, 0
    shi    r4, r7, 1920
    bsrli  r4, r3, 16
    andi   r4, r4, 255
    muli   r4, r4, 257
    shi    r4, r7, 3840
    shi    r4, r7, 5760
    bsrli  r4, r3, 8
    andi   r4, r4, 255
    muli   r4, r4, 257
    shi    r4, r7, 7680
    shi    r4, r7, 9600
    andi   r4, r3, 255
    muli   r4, r4, 257
    shi    r4, r7, 11520
    shi    r4, r7, 13440
    addik  r9, r9, -1
    bneid  r9, px
    addik  r7, r7, 15360         ; 8 HDMI rows
    addik  r8, r8, -1
    bneid  r8, col
    addik  r6, r6, 2

    ; ---- show it now (no need to wait for a render pass) ----
    lwi    r5, r20, O_SDI
    lwi    r3, r5, 0x14
    swi    r3, r0, shown_addr
    brlid  r15, SDI_PRESENT
    nop
out:
    lwi    r15, r1, 0
    lwi    r19, r1, 28
    lwi    r20, r1, 32
    rtsd   r15, 8
    addik  r1, r1, 40
SPLIT_HERE
; ---- hook 1: SDIDisplay::draw(r5 = SDIDisplay, r6 = buffer index), called only by the render pass ----
sdi_draw:
    addik  r1, r1, -40
    swi    r15, r1, 0
    swi    r20, r1, 32
    swi    r5, r1, 24
    swi    r6, r1, 36
    addik  r20, r0, GBASE
    brlid  r15, SYNC
    nop
    lwi    r5, r1, 24
    lwi    r6, r1, 36
    lwi    r15, r1, 0
    lwi    r20, r1, 32
    bneid  r3, sd_ret            ; menu open: stock HDMI widgets stay off
    addik  r1, r1, 40
    brid   SDI_DRAW              ; no menu: stock draw (tail call)
    nop
sd_ret:
    rtsd   r15, 8
    nop
'''


def assemble():
    g = lambda va: va - GBASE
    common = COMMON % dict(GBASE=GBASE, MASK=MENU_MASK, BG=BG, ORIGIN=SCALE_Y0 * 1920 + SCALE_X0,
                           O_UI=g(0x4889b4d0), O_SDI=g(0x4889b4f4), O_OVL=g(0x4889c574),
                           O_AVAIL=g(0x4889c55c), O_LCDPAL=g(0x4889e21c), O_HDMIPAL=g(0x4889e218))
    consts = dict(KYR=KYR, KYG=KYG, KYB=KYB, KBR=KBR, KBG=KBG, KBB=KBB,
                  KRR=KRR, KRG=KRG, KRB=KRB, C0F=C0F, FB=FB, HALF=1 << (FB - 1))
    # cross-piece symbols are numeric (always imm-prefixed), so sizes do not depend on them: 2 passes
    cross = {'flag_addr': PIECE_DRAW, 'shown_addr': PIECE_DRAW + 4, 'PAL_CONV': 0, 'SYNC': 0}
    src_copy, src_sdi = (SRC_COPY % consts).split('SPLIT_HERE')
    for _ in range(2):
        d = Asm(PIECE_DRAW, cross); draw = d.assemble(common + SRC_DRAW)
        c = Asm(PIECE_COPY, cross); copy = c.assemble(common + src_copy)
        h = Asm(PIECE_SDI, cross); sdi = h.assemble(common + src_sdi)
        cross['PAL_CONV'] = c.labels['pal_conv']; cross['SYNC'] = d.labels['sync']
    assert d.labels['flag'] == PIECE_DRAW and d.labels['shown'] == PIECE_DRAW + 4
    assert PIECE_DRAW + len(draw) <= DRAW_END, 'draw piece overflow: %d > %d' % (len(draw), DRAW_END - PIECE_DRAW)
    assert PIECE_COPY + len(copy) <= COPY_END, 'copy piece overflow: %d > %d' % (len(copy), COPY_END - PIECE_COPY)
    assert PIECE_SDI + len(sdi) <= SDI_END, 'sdi piece overflow: %d > %d' % (len(sdi), SDI_END - PIECE_SDI)
    L = dict(d.labels); L.update(c.labels); L.update(h.labels)
    return draw, copy, sdi, L, d.listing + [''] + c.listing + [''] + h.listing


def main():
    draw, copy, sdi, L, listing = assemble()
    s1 = open(os.path.join(W, 's1.bin'), 'rb').read()
    pre = s1[:12]; size0, = struct.unpack('<I', pre[4:8])
    stock = s1[12:12 + size0]
    phoff, = struct.unpack('>I', stock[28:32]); phnum, = struct.unpack('>H', stock[44:46])
    ph = [struct.unpack('>8I', stock[phoff + 32 * i: phoff + 32 * i + 32]) for i in range(phnum)]

    def foff(va):
        for p in ph:
            if p[0] == 1 and p[2] <= va < p[2] + p[4]: return p[1] + va - p[2]
        raise ValueError('va %08x not in file' % va)

    def put(e, va, data):
        o = foff(va); assert foff(va + len(data) - 1) == o + len(data) - 1
        e[o:o + len(data)] = data

    full = bytearray(stock)
    put(full, PIECE_DRAW, draw)
    put(full, PIECE_COPY, copy)
    put(full, PIECE_SDI, sdi)
    for va, old, lab in VTABLE:
        o = foff(va); cur, = struct.unpack('>I', full[o:o + 4])
        assert cur == old, '%08x: found %08x, expected %08x' % (va, cur, old)
        full[o:o + 4] = struct.pack('>I', L[lab])
    assert len(full) == size0 and full[:0xe0] == stock[:0xe0]                  # ELF + program headers
    shoff, = struct.unpack('>I', stock[32:36])
    assert full[shoff:] == stock[shoff:]                                       # section headers (+ .shstrtab before)

    blob = s1[12 + size0:]
    open(os.path.join(W, 'app_full.elf'), 'wb').write(full)
    open(os.path.join(W, 's1_full.bin'), 'wb').write(pre + bytes(full) + blob)
    with open(os.path.join(W, 'full.lst'), 'w') as f:
        f.write('\n'.join(listing) + '\n')
    print('draw piece %08x..%08x  %d of %d bytes' % (PIECE_DRAW, PIECE_DRAW + len(draw), len(draw), DRAW_END - PIECE_DRAW))
    print('copy piece %08x..%08x  %d of %d bytes' % (PIECE_COPY, PIECE_COPY + len(copy), len(copy), COPY_END - PIECE_COPY))
    print('sdi  piece %08x..%08x  %d of %d bytes' % (PIECE_SDI, PIECE_SDI + len(sdi), len(sdi), SDI_END - PIECE_SDI))
    print('  flag %08x  shown %08x  sync %08x  pal_conv %08x  sdi_draw %08x  entry %08x  entry_iface %08x'
          % (L['flag'], L['shown'], L['sync'], L['pal_conv'], L['sdi_draw'], L['entry'], L['entry_iface']))


if __name__ == '__main__':
    main()
    if os.path.exists(os.path.join(W, 'pack_en.bin')):   # emulator test data only (Ghidra MenuEmu3); optional
        emu_data()
