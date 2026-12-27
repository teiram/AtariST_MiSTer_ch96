#!/usr/bin/env python3
"""Random 68000 program for the ST bench, as a TOS image (word per line, $readmemh, offset 0 = $E00000).
usage: gen_prog.py seed out.hex [Mega STE speed register or - [flags]]   flags: v Viking on, c no reads of the video counter
(its value depends on the time, so runs with ROM waits differ there)    odd seeds: STE extras (DMA sound, scroll); the program runs from RAM and ROM"""
import random, sys
seed, out = int(sys.argv[1]), sys.argv[2]
FL = sys.argv[4] if len(sys.argv) > 4 else ''
R = random.Random(seed); M = {}
ROM = 0xE00000
def put(b, ws):
    for i, w in enumerate(ws): M[(b >> 1) + i] = w & 0xFFFF
def l(v): return [v >> 16 & 0xFFFF, v & 0xFFFF]
def movea(n, v): return [0x207C | n << 9] + l(v)
def regw(r, v): return [0x3D7C, v & 0xFFFF, r]            # move.w #v,(r,A6)   A6 = $FFFF8000
def regb(r, v): return [0x1D7C, v & 0xFF, r]              # move.b #v,(r,A6)
def d16(sz): return R.randrange(0, 0x3FFE) & (~1 if sz else ~0)
def ins():
    k, n, m = R.randrange(23), R.randrange(4), R.randrange(8); w = d16(1); b = d16(0)
    return ([0x3028 | m << 9 | n, w], [0x2028 | m << 9 | n, w], [0x1028 | m << 9 | n, b], [0x3140 | n << 9 | m, w],
            [0x2140 | n << 9 | m, w], [0x1140 | n << 9 | m, b], [0xD068 | m << 9 | n, w], [0xD168 | m << 9 | n, w],
            [0x4268 | n, w], [0x48E8 | n, 0x00FF, w], [0x4CE8 | n, 0x00FF, w], [0x4E71], [0xC0E8 | m << 9 | n, w],
            [0x30D8 | 4 << 9 | 5], [0x20D8 | 4 << 9 | 5], [0xD040 | m << 9 | n], [0xE048 | m], [0x4840 | m],
            [0x4EB9] + l(R.choice([0xE02000, 0xE02800, 0x010780])),
            regw(0x240 + 2 * R.randrange(16), R.getrandbits(12)), [0x302E | m << 9, 0x20A if 'c' in FL else 0x208],
            [0x3039 | m << 9] + l(ROM + 0x4000 + d16(1)), [0x2039 | m << 9] + l(ROM + 0x4000 + d16(1)))[k]
def safe():
    while True:
        i = ins()
        if i[0] != 0x4EB9: return i
def sub(n): return sum((safe() for _ in range(n)), []) + [0x4E75]
def ptrs(): return movea(0, 0x040000) + movea(1, 0x250000) + movea(2, 0x048000) + movea(3, 0x3C8000) + movea(4, 0x050000) + movea(5, 0x150000)
def blit():
    r = sum((regw(0xA00 + 2 * i, R.getrandbits(16)) for i in range(4)), [])
    r += regw(0xA20, R.choice([2, 4, -2])) + regw(0xA22, 2 * R.randrange(8)) + [0x2D7C] + l(0x60000 + d16(1)) + [0xA24]
    r += regw(0xA28, R.getrandbits(16)) + regw(0xA2A, 0xFFFF) + regw(0xA2C, R.getrandbits(16))
    r += regw(0xA2E, R.choice([2, 8])) + regw(0xA30, 2 * R.randrange(8)) + [0x2D7C] + l(0x68000 + d16(1)) + [0xA32]
    r += regw(0xA36, R.randrange(1, 12)) + regw(0xA38, R.randrange(1, 10)) + regb(0xA3A, R.randrange(4)) + regb(0xA3B, R.randrange(16))
    r += regb(0xA3D, R.randrange(16)) + regb(0xA3C, R.choice([0x80, 0xC0]) | R.randrange(16))
    return r + [0x082E, 7, 0xA3C, 0x66F8]                 # btst #7,(A3C,A6) / bne.s *-6
boot = [0x46FC, 0x2700, 0x2C7C] + l(0xFFFF8000) + regb(1, 0x0A)
boot += regb(0x201, 0x08) + regb(0x203, 0) + regb(0x20D, 0) + regb(0x20A, 2) + regb(0x260, seed % 3 if seed % 3 < 2 else 0)
for i in range(16): boot += regw(0x240 + 2 * i, R.getrandbits(12))
if seed & 1:
    boot += regb(0x265, R.randrange(16)) + regb(0x20F, 0)
    boot += regb(0x903, 9) + regb(0x905, 0) + regb(0x907, 0) + regb(0x90F, 9) + regb(0x911, 0x20) + regb(0x913, 0) + regb(0x921, 3) + regb(0x901, 3)
boot += movea(0, ROM + 0x8000) + movea(1, 0x010000) + [0x303C, 0x01FF, 0x22D8, 0x51C8, 0xFFFC]      # 2 KB to RAM
if len(sys.argv) > 3 and sys.argv[3] != "-": boot += regb(0xE21, int(sys.argv[3], 0))                                      # Mega STE speed register
if 'v' in FL: boot += movea(0, 0xC00000) + [0x303C, 0x017F, 0x4258, 0x51C8, 0xFFFC]            # Viking: 384 writes switch it on
boot += [0x4EF9] + l(0x010000)
put(0, l(0x03F000) + l(ROM + 0x100)); put(0x100, boot); put(0x2000, sub(40)); put(0x2800, sub(40))
main = ptrs()
for _ in range(6):
    main += sum((ins() for _ in range(25)), [])
    if R.random() < .7: main += blit()
main += [0x4EF9] + l(0x010000)
assert len(main) < 0x3C0
put(0x8000, main); put(0x8780, sub(20))
for a in range(0, 0xA000, 2): M.setdefault(a >> 1, R.getrandbits(16))
with open(out, "w") as f:
    for a in range(0x5000): f.write("%04x\n" % M[a])
