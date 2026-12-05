"""Builds the dusk city seen through the office windows (CityBackdrop,
scripts/roomSystem/city_backdrop.gd) into assets/sprites/city/.
Run: python3 city.py (needs Pillow). Every color is from art/apollo.gpl.

  sky.png        400 x 225, fixed to the screen: dusk bands, a few clouds
  city_far.png   hazy towers on the horizon      (drops 2 px a floor)
  city_mid.png   the middle distance             (drops 5 px a floor)
  city_near.png  the blocks across the street    (drops 10 px a floor)

The buildings are placed by hand (see FAR / MID / NEAR below), not rolled at
random: the windows of every room look at roughly the same 400 px of each
layer, so that stretch is laid out like a picture. The light comes from the
afterglow low on the horizon and from the left; lit offices come in clusters
of one color, the way a floor of an office tower stays lit late.

Skyline layers wrap sideways and are laid out as seen from the ground floor,
where row 40 of each is the top of the screen. Their last rows are one flat
color, which CityBackdrop continues below them.
"""
import os
import random
import sys
from PIL import Image

C = {
    # night blues and greys
    'nv0': (23, 32, 56), 'nv1': (37, 58, 94), 'nv2': (60, 94, 139), 'bl3': (79, 143, 186),
    'ink0': (9, 10, 20), 'ink1': (16, 20, 31), 'ink2': (21, 29, 40),
    'sl0': (32, 46, 55), 'sl1': (57, 74, 80), 'sl2': (87, 114, 119), 'sl3': (129, 151, 150),
    'sl4': (168, 181, 178),
    'pu0': (30, 29, 57),
    # the afterglow
    'lime': (208, 218, 145), 'tn3': (192, 148, 115), 'tn4': (215, 181, 148), 'tn5': (231, 213, 179),
    # lights and the sunlit tower
    'br1': (96, 44, 44), 'br2': (136, 75, 43), 'br3': (190, 119, 43), 'br4': (222, 158, 65),
    'br5': (232, 193, 112), 'or3': (218, 134, 62), 'rd3': (165, 48, 48), 'cy5': (164, 221, 219),
}


class Canvas:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.p = [[None] * w for _ in range(h)]

    def set(self, x, y, c, wrap=True):
        if wrap:
            x %= self.w
        if 0 <= x < self.w and 0 <= y < self.h:
            self.p[y][x] = c

    def get(self, x, y):
        return self.p[y][x % self.w] if 0 <= y < self.h else None

    def rect(self, x, y, w, h, c):
        for yy in range(y, y + h):
            for xx in range(x, x + w):
                self.set(xx, yy, c)

    def hline(self, x0, x1, y, c):
        for xx in range(x0, x1):
            self.set(xx, y, c)

    def vline(self, x, y0, y1, c):
        for yy in range(y0, y1):
            self.set(x, yy, c)

    def save(self, path):
        img = Image.new('RGBA', (self.w, self.h), (0, 0, 0, 0))
        px = img.load()
        for y in range(self.h):
            for x in range(self.w):
                c = self.p[y][x]
                if c is not None:
                    px[x, y] = C[c] + (255,)
        img.save(path)


def streaks(cv, rng, y0, y1, upper, lower, short=4, long=26, x0=0, x1=None):
    """Hands one band over to the next with broken horizontal dashes: the
    lower color shows up as a few long thin strokes first, then takes over."""
    x1 = cv.w if x1 is None else x1
    for y in range(y0, y1):
        t = (y - y0 + 0.5) / (y1 - y0)
        x = x0
        while x < x1:
            seg = rng.randint(short, long)
            c = lower if rng.random() < t * t * (3 - 2 * t) else upper
            cv.hline(x, min(x + seg, x1), y, c)
            x += seg


# --- Sky -----------------------------------------------------------------------

def cloud(cv, rng, x, y, length, c, under=None):
    """A long thin dusk cloud: a few stacked strokes, the middle one longest."""
    rows = [(0, 0, length)]
    for dy in (-1, 1, -2):
        a = int(length * rng.uniform(0.12, 0.4))
        b = int(length * rng.uniform(0.1, 0.45))
        if length - a - b > 6:
            rows.append((dy, a, length - b))
    for dy, a, b in rows:
        xx = x + a
        while xx < x + b:   # a stroke broken here and there
            run = rng.randint(6, 30)
            cv.hline(xx, min(xx + run, x + b), y + dy, c)
            xx += run + (rng.random() < 0.3) * rng.randint(1, 3)
    if under:   # the low sun catches the underside
        a = int(length * rng.uniform(0.2, 0.35))
        cv.hline(x + a, x + a + int(length * rng.uniform(0.2, 0.4)), y + 2, under)


def sky(out):
    W, H = 400, 225
    cv = Canvas(W, H)
    rng = random.Random(4)
    bands = [(0, 'nv0'), (26, 'nv1'), (56, 'sl1'), (80, 'sl2'), (100, 'sl3'), (120, 'lime'), (156, 'br5')]
    for i, (y0, c) in enumerate(bands):
        y1 = bands[i + 1][0] if i + 1 < len(bands) else H
        cv.rect(0, y0, W, y1 - y0, c)
    # Soft seams between the bands (the glow's seam is widest)
    seams = {26: 6, 56: 8, 80: 7, 100: 7, 120: 12, 156: 8}
    for i in range(1, len(bands)):
        y, c = bands[i]
        h = seams[y]
        streaks(cv, rng, y - h, y + h // 2, bands[i - 1][1], c)
    # Clouds: light strokes high up, darker ones against the glow
    cloud(cv, rng, 12, 40, 150, 'sl1')
    cloud(cv, rng, 238, 33, 110, 'sl1')
    cloud(cv, rng, 150, 68, 170, 'sl2')
    cloud(cv, rng, -30, 88, 120, 'sl1', under='sl3')
    cloud(cv, rng, 262, 94, 150, 'sl1', under='tn4')
    cloud(cv, rng, 84, 112, 140, 'sl2', under='tn5')
    # A few early stars, only in the darkest sky
    for x, y, c in [(46, 9, 'sl4'), (137, 19, 'sl3'), (211, 6, 'sl3'), (296, 14, 'sl4'), (361, 25, 'sl3'),
                    (383, 7, 'sl3'), (98, 27, 'sl2')]:
        cv.set(x, y, c, wrap=False)
    cv.set(296, 13, 'sl2', wrap=False)
    cv.set(296, 15, 'sl2', wrap=False)
    cv.save(os.path.join(out, 'sky.png'))


# --- Buildings -------------------------------------------------------------------

# Window grids: (window w, window h, gap x, gap y, side margin, top margin)
WIN = {
    'dots': (1, 1, 1, 2, 2, 3), 'tall': (1, 2, 2, 2, 2, 4), 'pair': (2, 1, 1, 2, 2, 3),
    'wide': (2, 2, 2, 2, 3, 4), 'big': (3, 3, 2, 3, 4, 5), 'tallbig': (2, 3, 2, 3, 3, 5),
    'band': None,
}


def roof(cv, b, L, x, w, top):
    """Whatever sits on top of the main block. Returns its tiers, (x, w, top)
    each, bottom first."""
    body, face = L['body'], L['face']
    kind = b.get('roof', 'flat')
    tiers = [(x, w, top)]
    if kind in ('step', 'crown'):
        steps = b.get('steps', [(max(2, w // 6), 10), (max(2, w // 6), 8)] if kind == 'step'
                      else [(2, 6), (2, 5), (2, 4), (1, 3)])
        tx, tw, tt = x, w, top
        for inset, h in steps:
            if tw - 2 * inset < 3:
                break
            tx, tw, tt = tx + inset, tw - 2 * inset, tt - h
            tiers.append((tx, tw, tt))
    for tx, tw, tt in tiers[1:]:
        bot = tiers[tiers.index((tx, tw, tt)) - 1][2]
        cv.rect(tx, tt, tw, bot - tt, body)
        f = min(b.get('face', L['facew']), max(1, tw // 4))
        cv.rect(tx, tt, f, bot - tt, face)
    tx, tw, tt = tiers[-1]
    if kind == 'slant':
        rise = b.get('rise', min(tw // 2, 10))
        for i in range(tw):
            h = round(rise * (tw - 1 - i) / max(1, tw - 1))   # high on the left
            cv.rect(tx + i, tt - h, 1, h, face if i < b.get('face', L['facew']) else body)
    if kind == 'dome':
        r = tw // 2
        cx = tx + tw / 2 - 0.5
        for yy in range(tt - r, tt):
            for xx in range(tx, tx + tw):
                if (xx - cx) ** 2 + ((yy - tt + 0.5) * 1.6) ** 2 <= (r + 0.3) ** 2:
                    cv.set(xx, yy, face if xx < cx - r * 0.35 else body)
        tt -= int(r / 1.6)
        tx, tw = int(cx) - 1, 3
    mast = b.get('mast')
    if mast or kind in ('spire', 'crown'):
        h = mast or b.get('spire', 14)
        mx = tx + b.get('mast_at', tw // 2)
        if kind == 'spire' and tw >= 5:   # a tapering cap under the needle
            cv.rect(mx - 1, tt - 3, 3, 3, body)
            tt -= 3
        cv.vline(mx, tt - h, tt, L['mast'])
        if b.get('crossbar'):
            cv.hline(mx - 1, mx + 2, tt - h // 2, L['mast'])
        cv.set(mx, tt - h - 1, 'rd3')
    if kind == 'water':   # the wooden tank on legs that every old block has
        wx = x + b.get('tank_at', 4)
        cv.vline(wx + 1, top - 3, top, body)
        cv.vline(wx + 6, top - 3, top, body)
        cv.hline(wx + 1, wx + 7, top - 2, body)
        cv.rect(wx, top - 10, 8, 7, body)
        cv.vline(wx, top - 10, top - 3, face)
        cv.hline(wx + 1, wx + 7, top - 11, body)
        cv.hline(wx + 2, wx + 6, top - 12, body)
        cv.set(wx + 3, top - 13, body)
        cv.set(wx + 4, top - 13, body)
    for ax, aw, ah in b.get('boxes', []):   # stair bulkheads, AC units
        cv.rect(x + ax, top - ah, aw, ah, body)
        cv.vline(x + ax, top - ah, top, face)
    if b.get('rail'):   # a dotted rooftop railing
        for xx in range(x + 1, x + w - 1, 2):
            cv.set(xx, top - 2, body)
        cv.hline(x + 1, x + w - 1, top - 3, body)
    if b.get('sign'):   # a billboard frame on the roof, its lamps lit
        sx, sw = b['sign']
        cv.rect(x + sx, top - 13, sw, 8, body)
        cv.vline(x + sx + 2, top - 5, top, body)
        cv.vline(x + sx + sw - 3, top - 5, top, body)
        for i in range(2, sw - 2, 3):
            cv.set(x + sx + i, top - 14, 'br5')
    return tiers


def lit_map(rng, cols, rows, n, spread):
    """Which windows are lit: a few rectangular clusters (one office each) and
    the odd stray light. Returns {(col, row): cluster index or -1}."""
    on = {}
    for k in range(n):
        cw = rng.randint(1, max(1, min(cols, rng.choice([2, 3, 3, 4, 6]))))
        ch = rng.randint(1, 3)
        c0 = rng.randint(0, max(0, cols - cw))
        r0 = rng.randint(0, max(0, min(rows, spread) - ch))
        for r in range(r0, r0 + ch):
            for c in range(c0, c0 + cw):
                if rng.random() < 0.93:
                    on[(c, r)] = k
    for _ in range(rng.randint(0, 2)):
        on.setdefault((rng.randrange(cols), rng.randrange(max(1, min(rows, spread + 4)))), -1)
    return on


def windows(cv, rng, b, L, x, w, top, bottom):
    style = b.get('win')
    if not style:
        return
    face_w = b.get('face', L['facew'])
    warm = b.get('warm', L['warm'])
    if style == 'band':   # a glass office block: one dark line per floor, some floors lit
        y = top + 4
        k = 0
        lit_rows = set(rng.sample(range(10), b.get('lights', 2)))
        while y < bottom:
            c = rng.choice(warm)
            seg = None
            if k in lit_rows:
                a = rng.randint(face_w + 1, max(face_w + 1, w - 6))
                seg = (x + a, x + min(w - 2, a + rng.randint(4, 14)))
            for xx in range(x + face_w + 1, x + w - 1):
                if seg and seg[0] <= xx < seg[1] and (xx - x) % 4:
                    cv.set(xx, y, c)
                elif L.get('glass'):
                    cv.set(xx, y, L['glass'])
            y += 4
            k += 1
        return
    ww, wh, gx, gy, mx, mt = WIN[style]
    x0 = x + max(mx, face_w + 1)
    cols = max(1, (x + w - mx - x0 + gx) // (ww + gx))
    rows = max(1, (bottom - top - mt) // (wh + gy))
    on = lit_map(rng, cols, rows, b.get('lights', 2), b.get('spread', 10))
    colors = [rng.choice(warm) for _ in range(8)]
    dark = b.get('dark', L.get('dark'))
    for r in range(rows):
        for c in range(cols):
            k = on.get((c, r))
            if k is None:
                col = dark
            elif k < 0:
                col = rng.choice(warm)
            else:
                col = colors[k % len(colors)]
            if col is None:
                continue
            px, py = x0 + c * (ww + gx), top + mt + r * (wh + gy)
            cv.rect(px, py, ww, wh, col)
            if k is not None and wh >= 3 and L.get('sill'):   # a dimmer bottom row
                cv.hline(px, px + ww, py + wh - 1, L['sill'].get(col, col))


def building(cv, rng, b, L):
    x, w, top = b['x'], b['w'], b['top']
    H = cv.h
    cv.rect(x, top, w, H - top, L['body'])
    cv.rect(x, top, b.get('face', L['facew']), H - top, L['face'])
    tiers = roof(cv, b, L, x, w, top)
    windows(cv, rng, b, L, x, w, top, H - L.get('stop', 30))
    for tx, tw, tt in tiers[1:]:   # a few lights up in the setbacks too
        if b.get('win') and b.get('win') != 'band' and tw >= 6:
            windows(cv, rng, dict(b, lights=1, spread=2), L, tx, tw, tt,
                    tiers[tiers.index((tx, tw, tt)) - 1][2] - 1)


def sunlit_tower(cv, rng, b):
    """The one glass tower still catching the sun: an orange face on the left
    (brighter toward the top), its shaded side in the city's navy."""
    x, w, top, side = b['x'], b['w'], b['top'], b['side']
    H = cv.h
    end = H - b.get('stop', 30)   # the grid stops here (the bottom is hidden anyway)
    fw = w - side
    # Shaded side, with a dim grid
    cv.rect(x + fw, top, side, H - top, 'nv1')
    for y in range(top + 3, end, 3):
        for xx in range(x + fw + 2, x + w - 1, 3):
            cv.set(xx, y, 'nv0')
    for y, xx in [(top + 21, 2), (top + 21, 5), (top + 24, 5), (top + 42, 8), (top + 63, 2), (top + 63, 5)]:
        cv.set(x + fw + xx, y, 'br4')
    # Sunlit face: bands of orange, light high up where it meets the sky
    bands = [(top, 'br5'), (top + 14, 'br4'), (top + 46, 'or3'), (top + 92, 'br3')]
    for i, (y0, c) in enumerate(bands):
        y1 = bands[i + 1][0] if i + 1 < len(bands) else H
        cv.rect(x, y0, fw, y1 - y0, c)
        if i:
            streaks(cv, rng, y0 - 5, y0 + 2, bands[i - 1][1], c, 2, 7, x, x + fw)
    # Mullions and floor lines, darker lower down
    for y in range(top + 2, end, 3):
        line = 'br3' if y < top + 46 else 'br2'
        for xx in range(x + 1, x + fw):
            if (xx - x) % 4 == 0 or rng.random() < 0.9:
                cv.set(xx, y, line)
    for xx in range(x + 4, x + fw, 4):
        cv.vline(xx, top + 2, end, 'br3' if xx < x + fw - 4 else 'br2')
    # The corner catches the light, and a broken glint runs down the glass
    cv.vline(x, top, end, 'br5')
    for y in range(top + 8, top + 70):
        if (y - top) % 9 < 6:
            cv.set(x + 6, y, 'br5')
    for y in range(top + 30, top + 60):
        if (y - top) % 7 < 3:
            cv.set(x + 14, y, 'br4' if y > top + 46 else 'br5')
    # Crown and mast
    cv.rect(x + 3, top - 5, fw - 3, 5, 'br4')
    cv.hline(x + 3, x + fw, top - 5, 'br5')
    cv.rect(x + fw, top - 5, side - 3, 5, 'nv1')
    cv.rect(x + 7, top - 9, 6, 4, 'or3')
    cv.rect(x + 13, top - 9, 3, 4, 'nv1')
    cv.vline(x + 10, top - 26, top - 9, 'br3')
    cv.hline(x + 9, x + 12, top - 17, 'br3')
    cv.set(x + 10, top - 27, 'rd3')


def paint(cv, L, buildings, seed):
    """Paints one row of buildings (one depth) onto the canvas."""
    rng = random.Random(seed)
    # Low roofs behind everything, so no gap between two buildings shows sky
    # all the way down
    x = 0
    while x < cv.w:
        w = rng.randint(8, 24)
        cv.rect(x, L['base'] + rng.randint(-5, 4), w, cv.h, L['body'])
        x += w
    for b in buildings:   # left to right; later ones stand in front
        if b.get('sunlit'):
            sunlit_tower(cv, rng, b)
        else:
            building(cv, random.Random(seed * 1000 + b['x']), b, L)


def skyline(out, name, L, buildings, seed):
    W, H = L['size']
    cv = Canvas(W, H)
    paint(cv, L, buildings, seed)
    cv.rect(0, H - 8, W, 8, L['body'])   # the last rows are one flat color
    cv.save(os.path.join(out, f'{name}.png'))


# Light in the windows: mostly warm incandescent, the odd cool screen
WARM_NEAR = ['br5', 'br5', 'br4', 'br4', 'tn4', 'cy5']
WARM_MID = ['br4', 'br4', 'br5', 'br3']

# Each layer: its size, the row its low roofs start at, the color of its walls,
# the sunlit face on their left (and how wide it usually is), what lights it has.
FAR_L = dict(size=(480, 300), base=164, body='nv2', face='bl3', facew=1, mast='nv2')
MID_L = dict(size=(560, 300), base=178, body='nv1', face='nv2', facew=3, mast='nv2', warm=WARM_MID, glass='nv0')
NEAR_L = dict(size=(640, 300), base=200, body='nv0', face='nv1', facew=2, mast='nv1', warm=WARM_NEAR,
              glass='ink2', sill={'br5': 'br4', 'br4': 'br3', 'tn4': 'tn3', 'cy5': 'bl3'})

# x, width, top row (screen row on the ground floor is top - 40), roof, windows.
# Only x 0..~420 (far) to 0..~470 (near) is ever seen; the rest just has to wrap.
FAR = [
    dict(x=0, w=26, top=158), dict(x=24, w=13, top=146, mast=6), dict(x=44, w=32, top=162),
    dict(x=80, w=16, top=150, roof='slant', rise=5),
    # downtown, behind the sunlit tower
    dict(x=98, w=13, top=110, roof='crown'),
    dict(x=112, w=9, top=98, roof='spire', spire=12, face=2),
    dict(x=124, w=19, top=128, roof='step', steps=[(3, 8)]),
    dict(x=150, w=26, top=154),
    dict(x=180, w=11, top=90, roof='spire', spire=16, face=2),
    dict(x=193, w=20, top=120, roof='step', steps=[(3, 7), (3, 6)]),
    dict(x=216, w=30, top=152),
    dict(x=250, w=14, top=126, mast=10, crossbar=True),
    dict(x=268, w=36, top=160),
    dict(x=310, w=24, top=152),
    dict(x=338, w=13, top=114, roof='crown'),
    dict(x=354, w=22, top=142, roof='dome'),
    dict(x=380, w=28, top=158),
    dict(x=410, w=10, top=120, roof='spire', spire=12),
    dict(x=424, w=30, top=154),
    dict(x=456, w=24, top=146, roof='step', steps=[(4, 6)]),
]

MID = [
    dict(x=0, w=36, top=160, win='tall', lights=2),
    dict(x=34, w=18, top=136, roof='step', steps=[(3, 8)], win='dots', lights=1),
    dict(x=56, w=30, top=168, win='pair', lights=2),
    dict(x=88, w=34, top=174, win='pair', lights=1),
    dict(x=124, w=17, top=78, roof='crown', win='tall', lights=3, spread=14),
    dict(x=144, w=26, top=152, roof='slant', rise=8, win='wide', lights=2),
    dict(x=172, w=22, top=130, win='tall', lights=2),
    dict(x=200, w=42, top=166, win='wide', lights=2),
    dict(x=246, w=24, top=142, roof='step', steps=[(3, 7)], win='dots', lights=1),
    dict(x=276, w=34, side=11, top=50, sunlit=True),
    dict(x=314, w=24, top=162, win='pair', lights=2),
    dict(x=342, w=27, top=76, roof='step', steps=[(3, 6), (3, 5)], mast=16, mast_at=7, win='band', lights=3),
    dict(x=372, w=26, top=148, roof='dome', win='tall', lights=2),
    dict(x=402, w=36, top=168, win='wide', lights=2),
    dict(x=440, w=18, top=126, roof='step', steps=[(3, 8)], win='dots', lights=1),
    dict(x=462, w=30, top=158, roof='slant', rise=8, win='tall', lights=2),
    dict(x=494, w=22, top=140, win='wide', lights=2),
    dict(x=520, w=40, top=164, win='tall', lights=2),
]

NEAR = [
    dict(x=0, w=50, top=114, roof='dome', mast=14, win='big', lights=3, spread=8, face=3, dark='ink2'),
    dict(x=52, w=42, top=174, roof='water', tank_at=24, win='wide', lights=2, boxes=[(5, 6, 4)]),
    dict(x=96, w=30, top=188, win='tall', lights=1, boxes=[(16, 7, 3)]),
    dict(x=124, w=56, top=162, win='big', lights=2, rail=True, sign=(8, 30)),
    dict(x=182, w=36, top=194, win='wide', lights=1, boxes=[(4, 5, 3), (20, 8, 5)]),
    dict(x=216, w=26, top=170, roof='water', tank_at=10, win='tallbig', lights=2),
    dict(x=244, w=60, top=186, win='wide', lights=2, boxes=[(40, 9, 6)]),
    dict(x=306, w=36, top=152, roof='step', steps=[(4, 7)], win='big', lights=2),
    dict(x=344, w=44, top=192, win='wide', lights=1, rail=True),
    dict(x=390, w=30, top=166, mast=18, mast_at=8, crossbar=True, win='tallbig', lights=2),
    dict(x=422, w=56, top=182, roof='water', tank_at=38, win='big', lights=2, boxes=[(6, 6, 4)]),
    dict(x=480, w=40, top=158, win='wide', lights=2, rail=True),
    dict(x=522, w=34, top=190, win='tall', lights=1, boxes=[(10, 7, 4)]),
    dict(x=558, w=46, top=170, roof='step', steps=[(5, 8)], win='big', lights=2),
    dict(x=606, w=34, top=192, roof='water', tank_at=6, win='wide', lights=1),
]


def main(out):
    os.makedirs(out, exist_ok=True)
    sky(out)
    skyline(out, 'city_far', FAR_L, FAR, 11)
    skyline(out, 'city_mid', MID_L, MID, 23)
    skyline(out, 'city_near', NEAR_L, NEAR, 5)
    print('ok')


if __name__ == '__main__':
    here = os.path.dirname(os.path.abspath(__file__))
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, '..', '..', 'assets', 'sprites', 'city'))
