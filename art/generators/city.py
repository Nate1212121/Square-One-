"""Builds the night city outside the tower (CityBackdrop,
scripts/roomSystem/city_backdrop.gd) into assets/sprites/city/. Since 2026-12-04
(late) it's the title screen's city itself (title_city.png, made by
design-reference/src/build_title_city.py), cut into two layers. The user, about
the old skyline: "This skyline looks ass and AI generated, use the title bg as
this bg as well". Each layer goes into art/city/*.aseprite first, then the
game's PNG is exported from it with the Aseprite CLI.
Run: python3 city.py (needs Pillow and Aseprite). Every color is from art/apollo.gpl.

  sky.png        400 x 225, fixed to the screen: the title's sky, moon, purple
                 clouds and stars, with no buildings in front
  buildings.png  400 x 225: the title's buildings, cut out of title_city.png
                 pixel for pixel, see-through everywhere else. They move with
                 the camera: they wrap sideways (none of them touches the left
                 or right edge) and sink as you climb.

With the buildings where the title has them, sky + buildings is title_city.png
exactly (the build checks it). The title's slime is not in the art: it's a
sprite of its own on the title screen (scenes/ui/title.tscn).

The dusk skyline helpers and the night buildings further down are no longer
used for the tower: intro_skyline.py still draws the intro's skyline with them.
"""
import os
import random
import subprocess
import sys
import tempfile
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ASEPRITE = '/Applications/Aseprite.app/Contents/MacOS/aseprite'
TITLE = os.path.join(HERE, '..', '..', 'assets', 'sprites', 'story', 'title_city.png')
ART = os.path.join(HERE, '..', 'city')                                # the .aseprite files
OUT = os.path.join(HERE, '..', '..', 'assets', 'sprites', 'city')     # the game's PNGs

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
    # the night (title screen's city): purples, the star core, a dim window
    'pl0': (36, 21, 39), 'pl1': (64, 39, 81), 'pl2': (122, 54, 123), 'wt': (235, 237, 233),
    'dm': (77, 43, 50),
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

# --- The night (2026-12-04) ------------------------------------------------------
# The title screen's night (design-reference/src/build_title_city.py ->
# assets/sprites/story/title_city.png), the same Apollo colors: a navy sky with an indigo
# glow under the moon (top right) and purple low down, the purple cloud banks, crisp
# 4-point stars. night_sky() is the title's sky as it's drawn there; the night buildings
# (night_building) draw intro_skyline.py's towers the title's way.

BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]

# The title's three cloud banks, row by row: y -> [(x0, x1), ...]
CLOUD_RUNS = {
    40: [(0, 15)], 41: [(0, 17)], 42: [(0, 19), (196, 209)], 43: [(0, 24), (192, 212)],
    44: [(0, 27), (188, 215)], 45: [(0, 30), (184, 227)], 46: [(0, 32), (181, 229)],
    47: [(0, 42), (180, 230)], 48: [(0, 45), (76, 84), (178, 231), (376, 385)],
    49: [(0, 46), (73, 101), (177, 232), (337, 346), (370, 392)],
    50: [(0, 47), (72, 104), (176, 232), (322, 396)], 51: [(0, 48), (70, 115), (175, 233), (318, 399)],
    52: [(0, 49), (66, 121), (175, 233), (316, 399)], 53: [(0, 129), (174, 234), (315, 399)],
    54: [(0, 131), (174, 235), (315, 399)], 55: [(0, 132), (174, 236), (314, 399)],
    56: [(0, 133), (173, 236), (314, 399)], 57: [(0, 134), (173, 236), (314, 399)],
    58: [(0, 135), (173, 237), (313, 399)], 59: [(0, 136), (173, 237), (313, 399)],
    60: [(0, 137), (173, 237), (312, 399)], 61: [(0, 138), (173, 237), (312, 399)],
    62: [(0, 138), (173, 237), (311, 399)], 63: [(0, 138), (174, 237), (311, 399)],
    64: [(0, 138), (174, 236), (310, 399)], 65: [(0, 138), (174, 236), (310, 399)],
    66: [(0, 138), (175, 235), (310, 399)], 67: [(0, 138), (176, 234), (310, 399)],
    68: [(0, 138), (178, 233), (310, 399)], 69: [(0, 138), (181, 232), (311, 399)],
    70: [(0, 137), (183, 229), (311, 399)], 71: [(0, 137), (184, 227), (311, 399)],
    72: [(0, 136), (185, 226), (312, 399)], 73: [(0, 136), (188, 224), (313, 399)],
    74: [(0, 135), (192, 201), (216, 223), (313, 399)], 75: [(0, 134), (314, 399)],
    76: [(0, 47), (59, 134), (315, 399)], 77: [(0, 45), (60, 133), (316, 399)],
    78: [(0, 44), (62, 133), (316, 399)], 79: [(0, 41), (63, 76), (89, 132), (317, 399)],
    80: [(13, 38), (64, 74), (90, 132), (319, 399)], 81: [(19, 34), (66, 74), (91, 132), (323, 399)],
    82: [(67, 73), (93, 130), (328, 399)], 83: [(69, 72), (331, 395)], 84: [(336, 393)],
    85: [(355, 387)], 86: [(360, 374)],
}
CLOUD_STARS = [(26, 62), (125, 60), (373, 84)]   # glowing through the clouds
# The title's stars, (x, y, kind): 'big' 7 x 7, 'tall' 5 wide x 7 tall, 'small' 5 x 5,
# 'dot' 1 px
STARS = [
    (85, 22, 'small'), (184, 27, 'tall'), (16, 141, 'big'), (173, 117, 'small'), (271, 83, 'small'),
    (341, 169, 'big'), (367, 28, 'dot'), (1, 1, 'small'),
]
MOON = (301.0, 21.5, 15.8)   # center and radius


def star(cv, x, y, kind):
    if kind == 'dot':
        cv.set(x, y, 'tn5', wrap=False)
        return
    arm = {'small': (2, 2), 'tall': (2, 3), 'big': (3, 3)}[kind]
    for i in range(-arm[0], arm[0] + 1):   # four points
        cv.set(x + i, y, 'tn5', wrap=False)
    for j in range(-arm[1], arm[1] + 1):
        cv.set(x, y + j, 'tn5', wrap=False)
    for dx in (-1, 0, 1):                  # a solid middle
        for dy in (-1, 0, 1):
            cv.set(x + dx, y + dy, 'tn5', wrap=False)
    cv.set(x, y, 'wt', wrap=False)


def night_sky(path):
    """sky.png: the title's sky, drawn the way build_title_city.py draws it, without the
    buildings in front (they move over it in the game)."""
    W, H = 400, 225
    cv = Canvas(W, H)
    for y in range(H):
        for x in range(W):
            # the glow (a wide ellipse over the top right) and purple low down, a few px
            # of ordered dither where they meet the navy
            d = (((x - 290) / 250.0) ** 2 + ((y + 20) / 95.0) ** 2) ** 0.5
            c = 'ink1'
            if max(0.0, min(1.0, 0.5 + (1.0 - d) * 10.0)) * 16 > BAYER[y % 4][x % 4]:
                c = 'pu0'
            if max(0.0, min(1.0, 0.5 + (y - (150.0 - 0.075 * x)) / 4.0)) * 16 > BAYER[y % 4][x % 4]:
                c = 'pl0'
            cv.set(x, y, c, wrap=False)
    for s in STARS:
        star(cv, *s)
    mx, my, r = MOON   # lit rim top left, shaded side bottom right
    for y in range(int(my - r) - 1, int(my + r) + 2):
        for x in range(int(mx - r) - 1, int(mx + r) + 2):
            fx, fy = x + 0.5, y + 0.5
            if (fx - mx) ** 2 + (fy - my) ** 2 > r * r:
                continue
            c = 'br5'
            if (fx - mx + 5) ** 2 + (fy - my + 5) ** 2 > r * r:
                c = 'br4'
            elif (fx - mx - 2.5) ** 2 + (fy - my - 2.5) ** 2 > r * r:
                c = 'tn5'
            cv.set(x, y, c, wrap=False)
    mask = {(x, y) for y, runs in CLOUD_RUNS.items() for x0, x1 in runs for x in range(x0, x1 + 1)}
    for x, y in mask:   # lit body, shaded underside
        cv.set(x, y, 'pl0' if any((x, y + k) not in mask for k in (1, 2, 3)) else 'pl1', wrap=False)
    for x, y in CLOUD_STARS:
        for dx, dy in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1), (2, 0), (-2, 0), (0, 2), (0, -2),
                       (1, 1), (-1, 1), (1, -1), (-1, -1)):
            cv.set(x + dx, y + dy, 'pl2', wrap=False)
    cv.save(path)


# Window grids, all windows the same: (w, h, gap x, gap y)
NIGHT_WIN = {
    'slit': (1, 3, 2, 3), 'dots': (1, 3, 2, 3), 'pair': (2, 3, 2, 3), 'tall': (2, 5, 2, 3),
    'band': (2, 5, 1, 3), 'wide': (3, 5, 3, 4), 'tallbig': (3, 7, 3, 4), 'big': (4, 6, 3, 5),
    'tower': (3, 9, 4, 5),
}


def night_windows(cv, L, x, w, top, bottom, style, wc):
    ww, wh, gx, gy = NIGHT_WIN[style]
    room = w - L['edge'] - 4                 # 2 px clear on each side
    cols = (room + gx) // (ww + gx)
    if cols < 1:
        return
    x0 = x + (w - L['edge'] - (cols * (ww + gx) - gx) + 1) // 2
    y = top + L['cap'] + L['wtop']
    while y + wh <= bottom:
        for c in range(cols):
            cv.rect(x0 + c * (ww + gx), y, ww, wh, wc)
        y += wh + gy


def night_building(cv, L, b, wc):
    """One building the title's way: a dark body, the roofs (L['cap'] rows) and the right
    edge (L['edge'] columns) lit by the moon, then a regular grid of windows all lit one
    color, wc (None: no windows)."""
    body, rim = L['body'], L['rim']
    x, w, top = b['x'], b['w'], b['top']
    tmp = Canvas(cv.w, cv.h)
    tmp.rect(x, top, w, cv.h - top, body)
    plain = dict(L, face=body, mast=body, facew=1)
    nb = {k: v for k, v in b.items() if k not in ('rail', 'sign')}
    tiers = roof(tmp, nb, plain, x, w, top) if b.get('roof') or b.get('mast') or b.get('boxes') else [(x, w, top)]
    xs = [(xx % cv.w) for xx in range(x - 3, x + w + 3)]
    mask = {(xx, yy) for xx in xs for yy in range(cv.h) if tmp.p[yy][xx] == body}
    for xx, yy in mask:
        lit = any((xx, yy - k) not in mask for k in range(1, L['cap'] + 1)) or \
            any(((xx + k) % cv.w, yy) not in mask for k in range(1, L['edge'] + 1))
        cv.set(xx, yy, rim if lit else body)
    if wc is None:
        return
    style = b.get('win', L['style'])
    night_windows(cv, L, x, w, top, cv.h - L['stop'], style, wc)
    for i, (tx, tw, tt) in enumerate(tiers[1:], 1):   # the setbacks have windows too
        if tw >= 7:
            night_windows(cv, L, tx, tw, tt, tiers[i - 1][2] - 2, style, wc)


# The title's window colors: orange, cream, yellow, blue, amber, tan; 'ink1' = dark
NIGHT_LIT = ['br3', 'tn5', 'br5', 'nv2', 'br4', 'tn3', 'ink1']
# Each depth: walls, moonlit roofs and right edges (rim, cap rows, edge columns), windows
# (style, colors, the share of buildings left dark, where the grid starts and stops).
NIGHT_FAR_L = dict(size=(480, 300), base=164, body='pu0', rim='nv1', cap=1, edge=1, style='slit',
                   lit=['nv2', 'br2', 'br3', 'dm'], unlit=0.3, wtop=3, stop=40)
NIGHT_MID_L = dict(size=(560, 300), base=178, body='nv0', rim='nv1', cap=1, edge=1, style='tall',
                   lit=NIGHT_LIT, unlit=0.0, wtop=3, stop=30)
NIGHT_NEAR_L = dict(size=(640, 300), base=200, body='nv0', rim='nv1', cap=2, edge=2, style='wide',
                    lit=NIGHT_LIT, unlit=0.0, wtop=4, stop=30)


# --- The title's buildings ------------------------------------------------------------
# Every box they cover in title_city.png, (x0, y0, x1, y1) inclusive: build_title_city.py's
# BACK and FRONT (a needle is a 1 px wide box on a little base).
BUILDING_BOXES = [
    # the buildings behind the others
    (47, 140, 70, 224), (91, 147, 99, 224), (156, 214, 160, 224), (246, 165, 261, 224),
    (374, 156, 382, 224),
    # the cream spire tower (left): body, narrow top, base and needle
    (71, 112, 92, 224), (75, 79, 89, 111), (81, 75, 83, 78), (82, 55, 82, 78),
    (112, 76, 142, 224),      # the tall orange one
    (161, 186, 193, 224),     # small yellow
    (205, 131, 234, 224),     # dark windows
    (262, 147, 301, 224),     # big cream windows
    # the blue tower (right): body, narrow top, base and needle
    (312, 104, 334, 224), (317, 80, 329, 103), (322, 76, 324, 79), (323, 61, 323, 79),
    (347, 116, 373, 224),     # amber windows
]


def buildings(path):
    """buildings.png: the title's buildings, cut out of title_city.png pixel for pixel;
    see-through everywhere else."""
    title = Image.open(TITLE).convert('RGBA')
    out = Image.new('RGBA', title.size, (0, 0, 0, 0))
    for x0, y0, x1, y1 in BUILDING_BOXES:
        box = (x0, y0, x1 + 1, y1 + 1)
        out.paste(title.crop(box), box[:2])
    out.save(path)


def check(folder):
    """The two layers put back together, nothing moved, are title_city.png; the buildings
    keep clear of the left and right edges (so they wrap sideways with no seam)."""
    title = Image.open(TITLE).convert('RGBA')
    sky = Image.open(os.path.join(folder, 'sky.png')).convert('RGBA')
    city = Image.open(os.path.join(folder, 'buildings.png')).convert('RGBA')
    assert sky.size == city.size == title.size == (400, 225), (sky.size, city.size, title.size)
    assert sky.getchannel('A').getextrema() == (255, 255), 'the sky has a hole'
    together = sky.copy()
    together.alpha_composite(city)
    assert together.tobytes() == title.tobytes(), 'sky + buildings is not title_city.png'
    for x in (0, city.width - 1):
        assert all(city.getpixel((x, y))[3] == 0 for y in range(city.height)), 'a building on the edge'


def main(out=OUT):
    tmp = tempfile.mkdtemp(prefix='city_')
    layers = {'sky': night_sky, 'buildings': buildings}
    for name, draw in layers.items():
        draw(os.path.join(tmp, name + '.png'))
    check(tmp)
    os.makedirs(ART, exist_ok=True)
    os.makedirs(out, exist_ok=True)
    for name in layers:
        doc = os.path.join(ART, name + '.aseprite')
        subprocess.run([ASEPRITE, '-b', os.path.join(tmp, name + '.png'), '--save-as', doc],
                       check=True, capture_output=True)                     # into Aseprite first
        subprocess.run([ASEPRITE, '-b', doc, '--save-as', os.path.join(out, name + '.png')],
                       check=True, capture_output=True)                     # then the game's PNG
    check(out)   # (and Aseprite changed nothing)
    print('wrote', ', '.join(os.path.join(ART, n + '.aseprite') for n in layers), 'and their PNGs in', out)


if __name__ == '__main__':
    main(sys.argv[1] if len(sys.argv) > 1 else OUT)
