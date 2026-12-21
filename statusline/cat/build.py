#!/usr/bin/env python3
import itertools, json, pathlib, subprocess

HERE = pathlib.Path(__file__).resolve().parent
# color: sheet, and whether cells on the edge keep the dark outline. Without it the white cat's
# pink ears flash; with it the ginger one turns patchy.
COLORS = {
    'grey': ('Cat_Grey.png', False),
    'ginger': ('Cat_Ginger.png', False),
    'grey_white': ('Cat_Grey_White.png', True),
}
# name: sheet rows as (row, frame count or columns), ms per frame, cells walked in each 250 ms, plays once
STATES = {
    'sit': ([(7, 8)], 500, [0], False),
    'tail': ([(2, 8)], 500, [0], False),
    'sleep': ([(46, 8)], 500, [0], False),
    'scared': ([(52, 8)], 250, [0], False),
    'walk': ([(5, 8)], 250, [1], False),
    'eat': ([(53, 4)], 250, [0], False),
    'dance': ([(21, 8)], 250, [0], False),
    'dead': ([(64, 4)], 250, [0], True),
    'spawn': ([(70, 10)], 250, [0], True),
    'sneak': ([(47, 4)], 500, [0], False),
    'pounce': ([(24, (3, 2, 3)), (25, (0, 0)), (26, (0,)), (27, (0,))], 250, [0, 0, 0, 4, 4, 2, 0], True),
    'dig': ([(77, 6)], 250, [0], False),
    'run': ([(39, 4)], 250, [2], False),
    'push': ([(79, 8)], 250, [0.5], False),
    'hurt': ([(56, 2)], 250, [0], False),
    'tilt': ([(9, 4), (13, 4)], 500, [0], False),
    'poop': ([(78, 4)], 500, [0], False),
    'rest': ([(45, 8)], 500, [0], False),
    'yes': ([(18, 8)], 250, [0], False),
    'no': ([(20, 8)], 250, [0], False),
}
# Sheet rows drawn in the air, and how many pixels to raise them.
LIFT = {25: 2, 26: 1}
# statusline.sh draws these itself and marks the cat with their number, one digit at most.
SCRIPT = ['sit', 'tail', 'sleep', 'scared', 'walk', 'eat', 'dance', 'dead']
W, C, Y0, CW, CH = 320, 32, 16, 14, 4
SPECIAL = {'': ' ', '12': 0x1FB82, '78': 0x2582, '123456': 0x1FB85, '345678': 0x2586,
 '1': 0x1CEA8, '2': 0x1CEAB, '7': 0x1CEA3, '8': 0x1CEA0, '35': 0x1FBE6, '46': 0x1FBE7,
 '12345678': 0x2588, '1234': 0x2580, '5678': 0x2584, '1357': 0x258C, '2468': 0x2590,
 '13': 0x2598, '24': 0x259D, '57': 0x2596, '68': 0x2597, '135678': 0x2599, '123457': 0x259B,
 '123468': 0x259C, '245678': 0x259F, '1368': 0x259A, '2457': 0x259E}
def key(bits):
    return ''.join(str(i + 1) for i in range(8) if bits[i])
# The octant block lists every pattern in binary order except the ones in SPECIAL. Counting them
# avoids unicodedata, which only knows these names from Python 3.14 on.
OCTANTS = [k for k in (key([n >> i & 1 for i in range(8)]) for n in range(256)) if k not in SPECIAL]
GLYPHS = {**{k: chr(0x1CD00 + i) for i, k in enumerate(OCTANTS)},
          **{k: g if isinstance(g, str) else chr(g) for k, g in SPECIAL.items()}}
def glyph(bits):
    return GLYPHS[key(bits)]
def dist(a, b):
    return 2*(a[0]-b[0])**2 + 4*(a[1]-b[1])**2 + 3*(a[2]-b[2])**2
def cell(px, outline):
    op = [p for p in px if p]
    if not op: return (' ', None, None)
    cols = sorted(set(op))
    if len(op) < 8:
        dark = [p for p in op if max(p) < 40]
        if outline and len(dark)*3 >= len(op): fg = dark[0]
        else: fg = min(cols, key=lambda c: sum(dist(c, p) for p in op))
        return (glyph([bool(p) for p in px]), fg, None)
    if len(cols) == 1: return ('█', cols[0], None)
    fg, bg = min(itertools.combinations(cols, 2), key=lambda ab: sum(min(dist(ab[0], p), dist(ab[1], p)) for p in op))
    return (glyph([dist(fg, p) <= dist(bg, p) for p in px]), fg, bg)
def frame(d, row, col, x0, dx0, outline):
    out = []
    for cy in range(CH):
        line = []
        for cx in range(CW):
            px = []
            for dy in range(4):
                for dx in range(2):
                    k = cx*2 + dx
                    x, y = x0 + dx0*k, row*C + Y0 + cy*4 + dy
                    y += LIFT.get(row, 0)
                    i = (y*W + col*C + x) * 4
                    inside = 0 <= x < C and y < (row + 1)*C
                    px.append(tuple(d[i:i+3]) if inside and d[i+3] else None)
            line.append(cell(px, outline))
        out.append(line)
    return out
def ansi(line):
    s, cur = '', None
    for g, fg, bg in line:
        st = (fg, bg)
        if g == ' ': st = (None, None)
        if st != cur:
            s += '\033[0m'
            if st[0]: s += '\033[38;2;%d;%d;%dm' % st[0]
            if st[1]: s += '\033[48;2;%d;%d;%dm' % st[1]
            cur = st
        s += g
    return s + '\033[0m'

def columns(sheet, cells):
    xs = [x for row, col in cells for y in range(C) for x in range(C)
          if sheet[((row*C + y)*W + col*C + x)*4 + 3]]
    return min(xs), max(xs)

for number, (color, (png, outline)) in enumerate(COLORS.items(), 1):
    sheet = subprocess.run(['magick', HERE / png, '-depth', '8', 'rgba:-'], check=True, capture_output=True).stdout
    folder = HERE / color
    folder.mkdir(exist_ok=True)
    cats = {}
    for name, (rows, ms, steps, once) in STATES.items():
        cells = [(row, col) for row, n in rows for col in (range(n) if isinstance(n, int) else n)]
        lo, hi = columns(sheet, cells)
        # Both windows hold the cat at the same place, so it turns around without jumping.
        left = C - 1 - max(0, C - 2*CW - lo)
        right = max(lo + hi - left, hi - 2*CW + 1)
        west = [[ansi(line) for line in frame(sheet, *c, left, -1, outline)] for c in cells]
        east = [[ansi(line) for line in frame(sheet, *c, right, 1, outline)] for c in cells]
        if name == 'dance':
            # The Dance row alone reads as plain tail wagging at this size, so the cat also turns around.
            west = [(west, east)[i // 2 % 2][i] for i in range(len(cells))]
        cats[name] = {'ms': ms, 'steps': steps, 'once': once, 'left': west,
                      'right': east if any(steps) or name == 'sneak' else west}
        if name in SCRIPT:
            body = '\n'.join("$'" + r.replace('\033', '\\033') + "'" for f in (west[-1:] if once else west) for r in f)
            (folder / f'{name}.sh').write_text(f'CAT_ID={SCRIPT.index(name) + 1}\nCAT_COLOR={number}\nCAT=(\n{body}\n)\n')
    (HERE / f'frames-{number}.json').write_text(json.dumps({'script': SCRIPT, 'cats': cats}))
