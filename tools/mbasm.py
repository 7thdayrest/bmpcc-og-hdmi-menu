"""Minimal MicroBlaze (big-endian) assembler for small patches.

Syntax, one statement per line, ';' or '#' starts a comment:
    label:
    addik r3, r0, 0x4889b4e8      # wide immediates get an automatic `imm` prefix
    lwi   r4, r3, 0x82
    brlid r15, 0x48807ef0         # numeric branch target = absolute address, PC-relative encoded
    bneid r10, loop               # label target
    nop
    .word 0x12345678
    .equ  NAME, value             # constant, usable anywhere a number is

Branches to labels are encoded with a 16-bit offset (error if out of range);
branches to numeric addresses always get an imm prefix (call far code).
An instruction that needs an imm prefix may not sit in a delay slot: the assembler refuses it.

    python mbasm.py --selftest
"""
import re, struct, sys

REG = {('r%d' % i): i for i in range(32)}

# Type A: op rd, ra, rb   -> (opcode, func)
TYPE_A = {
    'add': (0x00, 0), 'rsub': (0x01, 0), 'addk': (0x04, 0), 'rsubk': (0x05, 0),
    'cmp': (0x05, 1), 'cmpu': (0x05, 3), 'mul': (0x10, 0),
    'bsrl': (0x11, 0x000), 'bsra': (0x11, 0x200), 'bsll': (0x11, 0x400),
    'or': (0x20, 0), 'and': (0x21, 0), 'xor': (0x22, 0), 'andn': (0x23, 0),
    'lbu': (0x30, 0), 'lhu': (0x31, 0), 'lw': (0x32, 0), 'sb': (0x34, 0), 'sh': (0x35, 0), 'sw': (0x36, 0),
}
# Type B: op rd, ra, imm16
TYPE_B = {
    'addi': 0x08, 'rsubi': 0x09, 'addik': 0x0C, 'rsubik': 0x0D, 'muli': 0x18,
    'ori': 0x28, 'andi': 0x29, 'xori': 0x2A,
    'lbui': 0x38, 'lhui': 0x39, 'lwi': 0x3A, 'sbi': 0x3C, 'shi': 0x3D, 'swi': 0x3E,
}
SHIFT_I = {'bsrli': 0x000, 'bsrai': 0x200, 'bslli': 0x400}  # op 0x19, shift in low 5 bits
UNARY = {'sext8': 0x60, 'sext16': 0x61, 'sra': 0x01, 'srl': 0x41, 'src': 0x21}  # op 0x24 rd, ra
COND = {'eq': 0, 'ne': 1, 'lt': 2, 'le': 3, 'gt': 4, 'ge': 5}
DELAYED = set()


def enc_a(op, rd, ra, rb, func=0):
    return (op << 26) | (rd << 21) | (ra << 16) | (rb << 11) | func


def enc_b(op, rd, ra, imm):
    return (op << 26) | (rd << 21) | (ra << 16) | (imm & 0xffff)


def fits16(v):
    return -0x8000 <= v <= 0x7fff


class Asm:
    def __init__(self, base, equ=None):
        self.base = base
        self.equ = dict(equ or {})
        self.labels = {}

    def num(self, s):
        s = s.strip()
        if s in self.equ: return self.equ[s]
        m = re.fullmatch(r'(.+?)\s*([+-])\s*(\w+)', s)
        if m and not re.fullmatch(r'-?(0x[0-9a-fA-F]+|\d+)', s):
            a, op, b = m.groups()
            return self.num(a) + (self.num(b) if op == '+' else -self.num(b))
        return int(s, 0)

    def reg(self, s):
        return REG[s.strip().lower()]

    def parse(self, src):
        out = []
        for ln, line in enumerate(src.splitlines(), 1):
            line = re.split(r'[;#]', line, 1)[0].strip()
            while line:
                m = re.match(r'^([A-Za-z_]\w*):\s*(.*)$', line)
                if not m: break
                out.append(('label', m.group(1), ln)); line = m.group(2).strip()
            if not line: continue
            parts = line.split(None, 1)
            mn = parts[0].lower(); ops = [o.strip() for o in parts[1].split(',')] if len(parts) > 1 else []
            if mn == '.equ':
                self.equ[ops[0]] = self.num(ops[1]); continue
            out.append(('ins', (mn, ops), ln))
        return out

    def size(self, mn, ops):
        """Words emitted (1 or 2) for an instruction, decidable before labels are known."""
        if mn in TYPE_B:
            v = self.num(ops[2]) if not self._is_label(ops[2]) else 0
            return 1 if fits16(v) else 2
        if self._branch(mn) is not None:
            tgt = ops[-1]
            return 1 if self._is_label(tgt) else 2
        return 1

    def _is_label(self, s):
        s = s.strip()
        return re.fullmatch(r'[A-Za-z_]\w*', s) is not None and s not in self.equ and s.lower() not in REG

    @staticmethod
    def _branch(mn):
        """Return (kind, delay, link, cond) for immediate branches, else None."""
        if mn in ('bri', 'brid', 'brlid', 'brai', 'braid', 'bralid'):
            return ('u', 'd' in mn[2:], 'l' in mn[2:], None)
        m = re.fullmatch(r'b(eq|ne|lt|le|gt|ge)i(d?)', mn)
        if m: return ('c', m.group(2) == 'd', False, COND[m.group(1)])
        return None

    def assemble(self, src):
        items = self.parse(src)
        # pass 1: addresses
        pc = self.base
        for kind, v, ln in items:
            if kind == 'label':
                self.labels[v] = pc
            else:
                mn, ops = v
                pc += 4 * (1 if mn in ('nop', '.word', 'rtsd') else self.size(mn, ops))
        # pass 2: encode
        words = []; pc = self.base; prev_delay = False
        listing = []
        for kind, v, ln in items:
            if kind == 'label':
                listing.append('%08x          %s:' % (self.labels[v], v)); continue
            mn, ops = v
            try:
                ws, delay = self.encode(mn, ops, pc)
            except Exception as ex:
                raise SystemExit('line %d: %s %s: %s' % (ln, mn, ','.join(ops), ex))
            if prev_delay and len(ws) > 1:
                raise SystemExit('line %d: %s needs an imm prefix but sits in a delay slot' % (ln, mn))
            for w in ws:
                listing.append('%08x  %08x  %s %s' % (pc, w, mn, ', '.join(ops)))
                words.append(w); pc += 4
            prev_delay = delay
        self.listing = listing
        return b''.join(struct.pack('>I', w) for w in words)

    def encode(self, mn, ops, pc):
        if mn == 'nop': return [0x80000000], False
        if mn == '.word': return [self.num(ops[0]) & 0xffffffff], False
        if mn == 'rtsd': return [enc_b(0x2D, 0x10, self.reg(ops[0]), self.num(ops[1]))], True
        if mn in TYPE_A:
            op, func = TYPE_A[mn]
            return [enc_a(op, self.reg(ops[0]), self.reg(ops[1]), self.reg(ops[2]), func)], False
        if mn in UNARY:
            return [enc_a(0x24, self.reg(ops[0]), self.reg(ops[1]), 0, UNARY[mn])], False
        if mn in SHIFT_I:
            sh = self.num(ops[2]); assert 0 <= sh < 32
            return [enc_b(0x19, self.reg(ops[0]), self.reg(ops[1]), SHIFT_I[mn] | sh)], False
        if mn == 'imm':
            return [enc_b(0x2C, 0, 0, self.num(ops[0]))], False
        if mn in TYPE_B:
            v = self.num(ops[2])
            rd, ra = self.reg(ops[0]), self.reg(ops[1])
            if fits16(v): return [enc_b(TYPE_B[mn], rd, ra, v)], False
            v &= 0xffffffff
            return [enc_b(0x2C, 0, 0, v >> 16), enc_b(TYPE_B[mn], rd, ra, v & 0xffff)], False
        br = self._branch(mn)
        if br:
            kind, delay, link, cond = br
            tgt = ops[-1]
            absolute = mn.startswith('bra')
            if self._is_label(tgt):
                t = self.labels[tgt]; far = False
            else:
                t = self.num(tgt); far = True
            ipc = pc + (4 if far else 0)  # branch instruction address (after the imm prefix)
            off = t if absolute else t - ipc
            if kind == 'u':
                ra = (0x10 if delay else 0) | (0x08 if absolute else 0) | (0x04 if link else 0)
                rd = self.reg(ops[0]) if link else 0
                op, rA = 0x2E, ra
                w_rd, w_ra = rd, rA
            else:
                op = 0x2F; w_rd = cond | (0x10 if delay else 0); w_ra = self.reg(ops[0])
            if not far:
                if not fits16(off): raise ValueError('label branch out of range')
                return [enc_b(op, w_rd, w_ra, off)], delay
            off &= 0xffffffff
            return [enc_b(0x2C, 0, 0, off >> 16), enc_b(op, w_rd, w_ra, off & 0xffff)], delay
        raise ValueError('unknown mnemonic')


def selftest():
    # (address, expected words, source) taken from Ghidra listings of app.elf
    cases = [
        (0, 'fa61001c', 'swi r19, r1, 0x1c'), (0, 'e8a50034', 'lwi r5, r5, 0x34'),
        (0, 'e0650018', 'lbui r3, r5, 0x18'), (0, 'f0650018', 'sbi r3, r5, 0x18'),
        (0, 'f501001c', 'shi r8, r1, 0x1c'), (0, 'e505003a', 'lhui r8, r5, 0x3a'),
        (0, 'b60f0008', 'rtsd r15, 8'), (0, '3021ffe0', 'addik r1, r1, -0x20'),
        (0, '41254800', 'mul r9, r5, r9'), (0, '16491801', 'cmp r18, r9, r3'),
        (0, '1643d003', 'cmpu r18, r3, r26'), (0, '90a80061', 'sext16 r5, r8'),
        (0, '88639800', 'xor r3, r3, r19'), (0, 'a4e7fff8', 'andi r7, r7, -8'),
        (0, '64630402', 'bslli r3, r3, 2'), (0, '10a30000', 'addk r5, r3, r0'),
        (0, '80000000', 'nop'), (0, 'a863ffff', 'xori r3, r3, -1'),
        (0x4883a364, 'b0004889 e860b4f4', 'lwi r3, r0, 0x4889b4f4'),
        (0x48807f04, 'b000fff9 b9f4ce08', 'brlid r15, 0x487a4d10'),
        (0x48807f10, 'b9f4ff80', 'brlid r15, 0x48807e90'),
        (0x48839874, 'be030018', 'beqid r3, 0x4883988c'),
        (0x4883988c, 'be36ffd8', 'bneid r22, 0x48839864'),
        (0x48807eec, 'b8000004', 'bri 0x48807ef0'),
        (0x48811328, 'be52ffec', 'bltid r18, 0x48811314'),
        (0x488112f8, 'bc690038', 'blei r9, 0x48811330'),
    ]
    bad = 0
    for addr, exp, src in cases:
        a = Asm(addr)
        # near branches in the reference are encoded without imm: emulate with a label
        m = re.match(r'(\w+)\s+(.*?)(0x[0-9a-f]{8})$', src)
        if m and a._branch(m.group(1)) and len(exp.split()) == 1:
            tgt = int(m.group(3), 16)
            prog = '.equ dummy, 0\n'
            if tgt >= addr:
                gap = (tgt - addr) // 4 - 1
                prog += '%s %sT\n' % (m.group(1), m.group(2)) + 'nop\n' * gap + 'T: nop\n'
                got = a.assemble(prog)[:4].hex()
            else:
                a = Asm(tgt)
                gap = (addr - tgt) // 4 - 1
                prog += 'T: nop\n' + 'nop\n' * gap + '%s %sT\n' % (m.group(1), m.group(2))
                got = a.assemble(prog)[-4:].hex()
        else:
            got = ' '.join(a.assemble(src)[i:i + 4].hex() for i in range(0, len(a.assemble(src)), 4))
        ok = got == exp
        bad += not ok
        print('%s  %-28s %-18s %s' % ('ok ' if ok else 'BAD', src, got, '' if ok else 'want ' + exp))
    print('FAILED %d' % bad if bad else 'all %d passed' % len(cases))
    return bad == 0


if __name__ == '__main__':
    if '--selftest' in sys.argv:
        sys.exit(0 if selftest() else 1)
