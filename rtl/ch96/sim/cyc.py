#!/usr/bin/env python3
"""Same sequence of bus cycles (address, direction, data), whatever their timing?   cyc.py stock.log other.log"""
import sys
def cyc(f):
    out = []; prev = cur = None
    for l in open(f):
        p = l.split()
        if len(p) < 5: continue
        if p[2][0] == '0':
            if prev != '0': cur = [int(p[0]), p[1], None, None]; out.append(cur)
            cur[2], cur[3] = ('R', p[3]) if p[2][1] == '1' else ('W', p[4])
        prev = p[2][0]
    return out[:-1]
a, b = cyc(sys.argv[1]), cyc(sys.argv[2]); n = min(len(a), len(b))
d = [i for i in range(n) if a[i][1:] != b[i][1:]]
print("FAIL" if d or n < 1000 else "PASS", sys.argv[2], "%d cycles, %d different, time x %.4f" % (n, len(d), b[n-1][0] / a[n-1][0]), [(a[i], b[i]) for i in d[:3]] or "")
sys.exit(bool(d) or n < 1000)
