"""Builds the night city seen through the office windows (CityBackdrop,
scripts/roomSystem/city_backdrop.gd) into assets/sprites/city/.
Run: python3 city.py (needs Pillow).

  sky.png        400 x 225, fixed to the screen: gradient, stars, moon
  city_far.png   hazy towers on the horizon      (drops 2 px a floor)
  city_mid.png   the middle distance             (drops 5 px a floor)
  city_near.png  the blocks across the street    (drops 10 px a floor)

Skyline layers wrap sideways (draw them side by side forever), and are laid
out as seen from the ground floor, where row 40 of each is the top of the
screen (so tall buildings have room above it). Their last rows are one flat
color, which CityBackdrop continues below them.
"""
import os
import random
import sys
from PIL import Image

C = {
    'ink0': (9, 10, 20), 'ink1': (16, 20, 31), 'ink2': (21, 29, 40),
    'sl0': (32, 46, 55), 'sl1': (57, 74, 80), 'sl2': (87, 114, 119), 'sl3': (129, 151, 150),
    'sl4': (168, 181, 178), 'sl5': (199, 207, 204), 'wht': (235, 237, 233),
    'nv0': (23, 32, 56), 'nv1': (37, 58, 94), 'nv2': (60, 94, 139), 'bl3': (79, 143, 186),
    'bl4': (115, 190, 211), 'bl5': (164, 221, 219),
    'tn3': (192, 148, 115), 'tn4': (215, 181, 148), 'tn5': (231, 213, 179),
    'br1': (96, 44, 44), 'br2': (136, 75, 43), 'br3': (190, 119, 43), 'br4': (222, 158, 65), 'br5': (232, 193, 112),
    'pl2': (117, 36, 56), 'pl3': (165, 48, 48), 'pl4': (207, 87, 60),
    'pu0': (30, 29, 57), 'pu1': (64, 39, 81), 'pu2': (122, 54, 123),
}
BAYER4 = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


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
        return self.p[y][x % self.w]

    def rect(self, x, y, w, h, c):
        for yy in range(y, y + h):
            for xx in range(x, x + w):
                self.set(xx, yy, c)

    def save(self, path):
        img = Image.new('RGBA', (self.w, self.h), (0, 0, 0, 0))
        px = img.load()
        for y in range(self.h):
            for x in range(self.w):
                c = self.p[y][x]
                if c is not None:
                    px[x, y] = C[c] + (255,)
        img.save(path)


# --- Sky -----------------------------------------------------------------------

def sky(out):
    W, H = 400, 225
    cv = Canvas(W, H)
    # Bands, top to bottom, dithered into each other: deep night, navy,
    # and the city's glow along the bottom.
    stops = [(0, 'ink1'), (70, 'ink1'), (120, 'nv0'), (175, 'nv0'), (205, 'pu0'), (225, 'pu1')]
    for y in range(H):
        for i in range(len(stops) - 1):
            y0, c0 = stops[i]
            y1, c1 = stops[i + 1]
            if y0 <= y < y1 or (i == len(stops) - 2 and y >= y1 - 1):
                t = (y - y0) / max(1, (y1 - y0))
                break
        for x in range(W):
            cv.set(x, y, c1 if BAYER4[y % 4][x % 4] < t * 16 else c0, wrap=False)
    rng = random.Random(7)
    # Stars: dimmer lower down, where the glow washes them out
    for _ in range(70):
        x, y = rng.randrange(W), rng.randrange(0, 150)
        c = rng.choice(['sl2', 'sl2', 'sl3', 'sl3', 'sl4']) if y < 100 else 'sl1'
        cv.set(x, y, c, wrap=False)
    for x, y in [(52, 22), (214, 41), (128, 70), (371, 96), (288, 14)]:
        cv.set(x, y, 'sl5', wrap=False)
        for dx, dy in [(-1, 0), (1, 0), (0, -1), (0, 1)]:
            cv.set(x + dx, y + dy, 'sl2', wrap=False)
    # Moon
    mx, my, r = 330, 34, 8
    for y in range(my - r, my + r + 1):
        for x in range(mx - r, mx + r + 1):
            d2 = (x - mx) ** 2 + (y - my) ** 2
            if d2 <= r * r + 2:
                lit = (x - mx + 3) ** 2 + (y - my - 2) ** 2 <= (r + 1) ** 2   # shade at top-left
                cv.set(x, y, 'tn5' if lit else 'tn4', wrap=False)
            elif d2 <= (r + 2) ** 2 and BAYER4[y % 4][x % 4] < 4:
                cv.set(x, y, 'nv1', wrap=False)   # faint halo
    for x, y in [(327, 30), (328, 30), (334, 37), (331, 39), (335, 31)]:
        cv.set(x, y, 'tn3', wrap=False)
    cv.save(os.path.join(out, 'sky.png'))


# --- Skylines --------------------------------------------------------------------

def windows(cv, rng, x, w, top, bottom, spec, lit_frac):
    """A grid of windows on a building face."""
    ww, wh, gx, gy = spec['win']
    mx = spec['margin']
    style = rng.random()
    cols = max(1, (w - 2 * mx + gx) // (ww + gx))
    used = cols * (ww + gx) - gx
    x0 = x + (w - used) // 2
    row = 0
    y = top + spec['margin_top']
    lit_colors = spec['lit']
    floor_lit = {}
    while y + wh <= bottom:
        if row not in floor_lit:
            floor_lit[row] = rng.random() < spec.get('lit_floor', 0.08)   # whole floor on late
        for c in range(cols):
            on = floor_lit[row] or rng.random() < lit_frac
            if style < 0.25 and c % 2 == 1 and not floor_lit[row]:
                on = False
            col = rng.choice(lit_colors) if on else spec['dark_win']
            if col is None:
                continue
            for dy in range(wh):
                for dx in range(ww):
                    cv.set(x0 + c * (ww + gx) + dx, y + dy, col)
        y += wh + gy
        row += 1


def building(cv, rng, x, w, top, spec):
    body, edge, rim = spec['body'], spec['edge'], spec['rim']
    H = cv.h
    kind = rng.choices(spec['kinds'], spec['kind_w'])[0]
    tiers = [(x, w, top)]
    if kind == 'setback' and w >= 14:
        inset = max(2, w // 6)
        tiers.append((x + inset, w - 2 * inset, top - rng.randint(8, 18)))
        if w >= 24 and rng.random() < 0.6:
            inset2 = inset + max(2, w // 7)
            tiers.append((x + inset2, w - 2 * inset2, tiers[-1][2] - rng.randint(6, 14)))
    for (tx, tw, tt) in tiers:
        cv.rect(tx, tt, tw, H - tt, body)
        for yy in range(tt, H):           # moonlit right edge
            cv.set(tx + tw - 1, yy, edge)
        for xx in range(tx, tx + tw):     # roof line
            cv.set(xx, tt, rim)
    top_tier = tiers[-1]
    tx, tw, tt = top_tier
    if kind == 'slant':
        # a sloped roof rising to the right
        rise = min(tw // 2, 12)
        for i in range(tw):
            h = int(rise * i / max(1, tw - 1))
            for yy in range(tt - h, tt):
                cv.set(tx + i, yy, body)
            cv.set(tx + i, tt - h, rim)
    if kind == 'spire' or (kind == 'setback' and rng.random() < 0.4):
        sx = tx + tw // 2
        sh = rng.randint(6, 16)
        for yy in range(tt - sh, tt):
            cv.set(sx, yy, edge)
        cv.set(sx, tt - sh - 1, spec['beacon'])
    if spec.get('roof_props') and kind == 'box':
        r = rng.random()
        if r < 0.35 and tw >= 14:          # water tower
            wx = tx + rng.randint(2, tw - 10)
            cv.rect(wx + 1, tt - 9, 6, 6, body)
            for yy in range(tt - 9, tt - 3):
                cv.set(wx + 6, yy, edge)
            for xx in range(wx, wx + 8):
                cv.set(xx, tt - 10, rim if 0 < xx - wx < 7 else body)
            cv.set(wx + 3, tt - 11, rim)
            cv.set(wx + 4, tt - 11, rim)
            for yy in range(tt - 3, tt):
                cv.set(wx + 1, yy, edge)
                cv.set(wx + 6, yy, edge)
        elif r < 0.65 and tw >= 10:        # AC units
            for _ in range(rng.randint(1, 2)):
                ax = tx + rng.randint(1, tw - 6)
                cv.rect(ax, tt - 3, 5, 3, body)
                for xx in range(ax, ax + 5):
                    cv.set(xx, tt - 3, rim)
        elif r < 0.8 and tw >= 18:         # a sign on the roof
            sw = min(tw - 4, rng.randint(12, 20))
            sx = tx + (tw - sw) // 2
            col = rng.choice(spec['sign'])
            for yy in range(tt - 8, tt - 3):
                for xx in range(sx, sx + sw):
                    on = (yy in (tt - 7, tt - 5)) and (xx - sx) % 3 != 2 and 1 <= xx - sx < sw - 1
                    cv.set(xx, yy, col if on else body)
            for yy in range(tt - 3, tt):
                cv.set(sx + 1, yy, edge)
                cv.set(sx + sw - 2, yy, edge)
    # Each tier gets its own windows, down to the roof of the (wider) tier
    # below it, so the grids of a stepped building don't overlap.
    lit = rng.uniform(*spec['lit_frac'])
    bottoms = [cv.h - spec['fade']] + [bt - 2 for (_, _, bt) in tiers[:-1]]
    for (bx, bw, bt), bottom in zip(tiers, bottoms):
        windows(cv, rng, bx, bw - 1, bt, bottom, spec, lit)
    # ledges every few floors on near buildings
    if spec.get('ledges'):
        step = spec['win'][1] + spec['win'][3]
        for (bx, bw, bt), bottom in zip(tiers, bottoms):
            yy = bt + spec['margin_top'] + step * rng.randint(3, 5) - 1
            while yy < bottom:
                for xx in range(bx, bx + bw):
                    cv.set(xx, yy, spec['rim'] if xx < bx + bw - 1 else spec['edge'])
                yy += step * rng.randint(4, 7)


def skyline(out, name, spec, seed):
    W, H = spec['size']
    cv = Canvas(W, H)
    rng = random.Random(seed)
    x = 0
    while x < W:
        w = rng.randint(*spec['width'])
        top = rng.randint(*spec['top'])
        building(cv, rng, x, w, top, spec)
        x += w + rng.choice(spec['gaps'])
    # The bottom rows are one flat color (CityBackdrop carries it on down)
    for y in range(H - spec['fade'], H):
        t = (y - (H - spec['fade'])) / spec['fade']
        for xx in range(W):
            if cv.get(xx, y) is None or BAYER4[y % 4][xx % 4] < t * 20:
                cv.set(xx, y, spec['body'])
    for y in range(H - 4, H):
        for xx in range(W):
            cv.set(xx, y, spec['body'])
    cv.save(os.path.join(out, f'{name}.png'))


FAR = dict(size=(480, 300), width=(8, 22), top=(98, 158), gaps=[0, 0, 1, 3, 6],
           body='nv1', edge='nv2', rim='nv2', beacon='pl3',
           kinds=['box', 'setback', 'spire', 'slant'], kind_w=[4, 3, 2, 1],
           win=(1, 1, 2, 2), margin=2, margin_top=3, fade=30,
           lit=['nv2', 'nv2', 'nv2', 'br2'], dark_win=None, lit_frac=(0.05, 0.25), lit_floor=0.0)
MID = dict(size=(560, 300), width=(16, 38), top=(58, 128), gaps=[0, 0, 2, 5, 10],
           body='pu0', edge='nv1', rim='nv1', beacon='pl3',
           kinds=['box', 'setback', 'spire', 'slant'], kind_w=[4, 3, 2, 1],
           win=(1, 2, 2, 2), margin=3, margin_top=4, fade=30,
           lit=['br3', 'br3', 'br2', 'nv2', 'tn3'], dark_win=None, lit_frac=(0.08, 0.3), lit_floor=0.04)
NEAR = dict(size=(640, 300), width=(30, 62), top=(40, 118), gaps=[0, 0, 4, 9, 16],
            body='ink1', edge='ink2', rim='sl0', beacon='pl4',
            kinds=['box', 'box', 'setback', 'spire'], kind_w=[4, 2, 2, 1],
            win=(2, 3, 3, 3), margin=4, margin_top=5, fade=24,
            lit=['br4', 'br4', 'br5', 'tn4', 'bl4', 'br3'], dark_win='ink2', lit_frac=(0.08, 0.3), lit_floor=0.05,
            roof_props=True, ledges=True, sign=['pl4', 'bl4', 'br5'])


def main(out):
    os.makedirs(out, exist_ok=True)
    sky(out)
    skyline(out, 'city_far', FAR, 11)
    skyline(out, 'city_mid', MID, 23)
    skyline(out, 'city_near', NEAR, 5)
    print('ok')


if __name__ == '__main__':
    here = os.path.dirname(os.path.abspath(__file__))
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, '..', '..', 'assets', 'sprites', 'city'))
