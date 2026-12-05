"""Builds the award hall's art: the building where the awards are handed out.
Art deco: black marble trimmed with gold, dark purple velvet walls, red seats.

  assets/tile sets/office/award_hall.png             source 0 ("Foreground") of
                                                     office_award_hall_tileset.tres
  assets/tile sets/office/award_hall_background.png  source 1 ("Background")
  assets/tile sets/office/award_hall_props.png       source 3 ("Award Hall Props")
  assets/sprites/award_hall/                         the award room's set pieces:
      audience_<row>_slimes.png  the slimes in one row of seats, seen from behind
                                 (one frame per look; see AUDIENCE_VARIANTS)
      audience_<row>_seat.png    the back of one seat in that row
      tv.png                     the TV's casing (the screen is a hole: see TV_SCREEN)
      tv_static.png              4 frames of static, the size of the screen
      sunburst.png               the deco sunburst behind the stage
      spot_cone.png              a stage spotlight's beam, ceiling to stage floor

Run: python3 award_hall.py            (needs Pillow)
     python3 award_hall.py --preview out.png   also renders a mock room
     python3 award_hall.py --tres     prints the props atlas tiles for the .tres

office_award_hall_tileset.tres is office_penthouse_tileset.tres with these three
textures swapped in and source 3 ("Award Hall Props") holding the --tres tiles; if
you move or add a prop, paste the new --tres output over that source's tiles.

Foreground: same layout as every office theme (see scripts/tiles/metal_autotile.gd),
traced from office/lobby.png so the shapes stay identical. The block's frame becomes
a deco double rule in gold (gold, a black gap, a thinner gold line), its inside
black marble with violet veins. The thin platforms are gilded with a purple inlay,
the breakable block is a gift box, the "water" a fall of glitter; spikes stay as
they are so hazards read the same on every floor.

Background: built by office_backgrounds.py's code, with a deco fan wallpaper (the
'deco' pattern below) in dark purple and gold trim.

Props: 8x8 cells, 16 x 5 of them, anchored at their bottom-left cell (the ones that
hang from the ceiling at their top-left). PROPS lists where each one is.
"""
import argparse
import math
import os
import random
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import office_backgrounds as ob                                       # noqa: E402
import penthouse                                                      # noqa: E402
from penthouse import Canvas, mirror, sprite, autotile_cell, T        # noqa: E402

ROOT = os.path.join(HERE, '..', '..')
TILES = os.path.join(ROOT, 'assets', 'tile sets', 'office')
SPRITES = os.path.join(ROOT, 'assets', 'sprites', 'award_hall')

# --- Apollo palette (art/apollo.gpl), one character per color ----------------
PAL = dict(penthouse.PAL)
PAL.update({
    'A': (208, 218, 145),   # pale lime
    'U': (162, 62, 140),    # magenta
    'Q': (198, 81, 151),    # pink
    'Z': (223, 132, 165),   # light pink
})
ALPHA = {
    'e': (235, 237, 233, 150),   # glass edge / highlight
    'f': (164, 221, 219, 60),    # glass body
    'o': (232, 193, 112, 120),   # warm glow around a lit bulb
    's': (235, 237, 233, 34),    # glare on the TV's glass
    'd': (235, 237, 233, 70),    # brighter glare
}


def rgba(ch):
    if ch in ('.', ' '):
        return None
    if ch in ALPHA:
        return ALPHA[ch]
    return PAL[ch] + (255,)


def to_image(rows):
    img = Image.new('RGBA', (len(rows[0]), len(rows)), (0, 0, 0, 0))
    px = img.load()
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            c = rgba(ch)
            if c:
                px[x, y] = c
    return img


def recolor_rows(rows, mapping):
    return [''.join(mapping.get(ch, ch) for ch in r) for r in rows]


# =============================================================================
# Foreground
# =============================================================================

FRAME_LIT = ['H', 'K', 'G']     # top & left, outside -> in: gold rule, black gap, thin gold line
FRAME_SHADE = ['Y', 'K', 'y']   # bottom & right


def marble(x, y):
    """Black marble inside the blocks, a violet vein on the same diagonal as the
    lobby's stripes. Period 8, so every tile lines up."""
    x %= T
    y %= T
    d = (x + y) % T
    if d == 0:
        return 'P' if x in (2, 3) else 'p'
    if d == 1 and x in (5, 6):
        return 'p'          # a little fork off the vein
    if (x, y) == (6, 6):
        return 'p'
    return 'j'


# Lobby template colors
L_OUTER = (168, 181, 178, 255)   # frame, outer 2 px
L_INNER = (129, 151, 150, 255)   # frame inner line / scuffs
L_DARK = (16, 20, 31, 255)       # scuffs
FRAME = (L_OUTER, L_INNER, L_DARK)


def frame_color(side_lit, band, template):
    if template == L_DARK:
        return 'K'
    return (FRAME_LIT if side_lit else FRAME_SHADE)[min(band, 2)]


GIFT_BOX = [   # the breakable block: a purple gift box, gold ribbon
    "kkkkkkkk",
    "kuuGYuuk",
    "kuPGYPuk",
    "kGGHGGGk",
    "kYYGYYYk",
    "kPPGYPPk",
    "kpPGYPpk",
    "kkkkkkkk",
]


def build_foreground(template_path):
    src = Image.open(template_path).convert('RGBA')
    out = src.copy()
    px = out.load()

    def put(x, y, ch):
        c = rgba(ch)
        px[x, y] = c if c else (0, 0, 0, 0)

    # --- The 5x5 block and the 1-thick pillar -------------------------------
    for (x0, y0, x1, y1) in ((0, 0, 39, 39), (40, 0, 47, 39)):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                c = src.getpixel((x, y))
                if c[3] == 0:
                    continue
                if c not in FRAME:
                    put(x, y, marble(x, y))
                    continue
                d = {'t': y - y0, 'l': x - x0, 'b': y1 - y, 'r': x1 - x}
                side = min(d, key=lambda k: (d[k], 'tlbr'.index(k)))
                put(x, y, frame_color(side in 'tl', d[side], c))

    # --- Inner corners (notches): the frames of two neighbors meet ----------
    notches = [((48, 0), (7, 7), False, False),   # NOTCH_BR
               ((56, 0), (0, 7), False, True),    # NOTCH_BL
               ((48, 8), (7, 0), True, False),    # NOTCH_TR
               ((56, 8), (0, 0), True, True)]     # NOTCH_TL
    for (ox, oy), (cx, cy), v_lit, h_lit in notches:
        for ly in range(T):
            for lx in range(T):
                x, y = ox + lx, oy + ly
                c = src.getpixel((x, y))
                if c[3] == 0:
                    continue
                if c not in FRAME:
                    put(x, y, marble(x, y))
                    continue
                dv, dh = abs(ly - cy), abs(lx - cx)
                if dv >= dh:
                    put(x, y, frame_color(v_lit, dv, c))
                else:
                    put(x, y, frame_color(h_lit, dh, c))

    def recolor(box, mapping):
        x0, y0, x1, y1 = box
        for y in range(y0, y1):
            for x in range(x0, x1):
                c = src.getpixel((x, y))
                if c[3] == 0 or c[:3] not in mapping:
                    continue
                m = mapping[c[:3]]
                px[x, y] = PAL[m] + (c[3],) if isinstance(m, str) else m

    # Thin one-way platforms (4..6, 5): a gilded ledge with a purple inlay
    recolor((32, 40, 56, 48), {
        (168, 181, 178): 'G',
        (129, 151, 150): 'Y',
        (16, 20, 31): 'K',
    })
    for x in range(32, 56):
        if src.getpixel((x, 40))[:3] == (168, 181, 178):
            put(x, 40, 'H')
        if src.getpixel((x, 42))[:3] == (129, 151, 150):
            put(x, 42, 'u')
    # Pole: grid (6,3) and plus (6,2), brass
    recolor((48, 16, 56, 32), {
        (235, 237, 233): 'H',
        (168, 181, 178): 'Y',
        (16, 20, 31): 'b',
    })
    # Breakable (6,4): a gift box
    for y, row in enumerate(GIFT_BOX):
        for x, ch in enumerate(row):
            put(48 + x, 32 + y, ch)
    # "Water" (0..3, 5), 4 animation frames: a fall of glitter
    recolor((0, 40, 32, 48), {
        (57, 74, 80): (64, 39, 81, 205),
        (115, 190, 211): (162, 62, 140, 150),
    })
    for y in range(40, 48):     # the shimmer that moves from frame to frame
        for x in range(0, 32):
            c = src.getpixel((x, y))
            if c[:3] == (235, 237, 233) and c[3]:
                px[x, y] = (232, 193, 112, min(255, c[3] + 90))
    for f in range(4):          # sparkles, a different spot each frame
        for i, (bx, by) in enumerate(((2, 6), (6, 2), (3, 4))):
            x, y = f * T + (bx + f) % T, 40 + (by - 2 * f) % T
            px[x, y] = (PAL['W'] if i % 2 else PAL['H']) + (235,)
    return out


# =============================================================================
# Background (office_backgrounds.py does the work; we add a wallpaper pattern)
# =============================================================================

BG_THEME = dict(pattern='deco', wall=('ink1', 'pu0', 'pu1'), trim=('br2', 'br3', 'br4'),
                frame=('br2', 'br3', 'br4'), blind=('pu1', 'pu2'),
                plate=('br2', 'br3', 'br4', 'br5'), crown_gap=False)

_office_wall_tile = ob.wall_tile


def deco_wall_tile(theme, variant):
    """Fan wallpaper: rows of arcs, each row half a fan over from the last.
    Tiles with itself every way; the variants add a gold fleck or a scuff."""
    if theme['pattern'] != 'deco':
        return _office_wall_tile(theme, variant)
    d, b, l = theme['wall']
    t = ob.Tile(b)
    for y in range(T):
        for x in range(T):
            if y < 4:
                centers = [(4, 4)]
            else:
                centers = [(0, 8), (8, 8)]
            for cx, cy in centers:
                r = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
                if 3.0 <= r < 4.0:
                    t.set(x, y, l)
                elif r < 1.0:
                    t.set(x, y, d)     # the fan's hub
    if variant == 1:
        t.set(4, 1, 'br2')             # a gold fleck at the top of a fan
    elif variant == 2:
        t.set(0, 5, 'br2')
    elif variant == 3:
        t.set(6, 2, d)                 # a worn spot
    return t


ob.wall_tile = deco_wall_tile   # crown, rail, base... draw over this too


def build_background():
    return ob.to_image(ob.build(BG_THEME))


# =============================================================================
# Props
# =============================================================================

def star_points(cx, cy, r_out, r_in, n=5, rot=-math.pi / 2):
    pts = []
    for i in range(n * 2):
        r = r_out if i % 2 == 0 else r_in
        a = rot + i * math.pi / n
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def inside_poly(x, y, pts):
    inside = False
    j = len(pts) - 1
    for i in range(len(pts)):
        xi, yi = pts[i]
        xj, yj = pts[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
            inside = not inside
        j = i
    return inside


def fill_star(c, cx, cy, r_out, r_in, light='H', mid='G', dark='Y', edge='y'):
    pts = star_points(cx, cy, r_out, r_in)
    w, h = c.w, c.h
    solid = {(x, y) for y in range(h) for x in range(w) if inside_poly(x + 0.5, y + 0.5, pts)}
    for (x, y) in solid:
        lit = (x - cx) + (y - cy) < -1
        shade = (x - cx) + (y - cy) > 2
        ch = light if lit else dark if shade else mid
        if any((x + dx, y + dy) not in solid for dx, dy in ((1, 0), (0, 1))):
            ch = edge if not lit else ch
        c.set(x, y, ch)
    return c


# --- hangs from the ceiling ------------------------------------------------------

def stage_light():
    """A theater light on a yoke, clamped to a pipe, aimed down: lit."""
    return sprite(2, 2, [
        "kkkkkkkkkkkkkkkk",
        "2222222222222222",
        "kkkkkkkKKkkkkkkk",
        "......k23k......",
        "...kkkkkkkkkk...",
        "...k2......2k...",
        "...k1.kkkk.1k...",
        "...k1k2332kYk...",
        "...k1k1221kYk...",
        "...k1k1221k1k...",
        "...kKk1111kKk...",
        ".....kKkkKk.....",
        ".....kHHHHk.....",
        ".....oHWWHo.....",
        "......oHHo......",
        ".......oo.......",
    ])


def bunting():
    """A string of pennants (tiles side by side)."""
    return sprite(2, 1, [
        "yyyyyyyyyyyyyyyy",
        ".QQQQQQ..GGGGGG.",
        ".ZQQQQU..HGGGGY.",
        "..QQQU....GGGY..",
        "..QQUU....GGYY..",
        "...QU......GY...",
        "...U.......Y....",
        "................",
    ])


# --- 1 tall --------------------------------------------------------------------

def stage_monitor():
    """A wedge speaker on the stage floor, facing the performer."""
    return sprite(2, 1, [
        "................",
        "..........kkkkk.",
        ".......kkk1221k.",
        "....kkk11kK22Kk.",
        "..kk11K11kKKKKk.",
        ".k1K11K11k1kk1k.",
        "kk1111111k1111k.",
        "kkkkkkkkkkkkkkk.",
    ])


# --- 2 tall --------------------------------------------------------------------

def statuette():
    """The award: a little golden slime holding up a star, on a black base."""
    return sprite(1, 2, [
        "...H....",
        "..HGH...",
        "...GY...",
        "....G...",
        ".yGHGG..",
        "yGHGGGY.",
        "GHkGGkY.",
        "GGGGGGY.",
        "YGGGGYy.",
        ".yyyyy..",
        "..kYk...",
        "..kGk...",
        ".kkkkk..",
        "kjjjjjk.",
        "kjGHGjk.",
        "kkkkkkk.",
    ])


def trophy_table():
    """A table in a purple cloth with a gold fringe, set with awards."""
    c = Canvas(24, 16)
    c.stamp(0, 7, [
        "uuuuuuuuuuuuuuuuuuuuuuuu",
        "PuPuuuPuuuuuPuuuuuPuuuuP",
        "PPPuPPPPuPPPPPuPPPPPuPPP",
        "pPPPpPPPPPpPPPPPpPPPPPpP",
        "pPPpPPpPPPpPPpPPpPPPpPPp",
        "GYGYGYGYGYGYGYGYGYGYGYGY",
        "YyYyYyYyYyYyYyYyYyYyYyYy",
        "y.y.y.y.y.y.y.y.y.y.y.y.",
        "kkkkkkkkkkkkkkkkkkkkkkkk",
    ])
    c.stamp(1, 0, [            # a trophy cup
        "HHHHH.",
        "GGGGY.",
        "YGGYy.",
        ".YYy..",
        "..Y...",
        ".yGy..",
        ".kkk..",
    ])
    c.stamp(9, 0, [            # a statuette
        "..H..",
        ".HGH.",
        "..G..",
        ".GGY.",
        "GkGkY",
        "YGGYy",
        ".kGk.",
    ])
    c.stamp(16, 2, [           # a plaque
        "kkkkkk",
        "kGHHGk",
        "kYkkYk",
        "kYGGYk",
        "kkkkkk",
    ])
    return sprite(3, 2, c.rows())


def press_camera():
    """An old press camera on a tripod, flash dish up."""
    return sprite(2, 2, [
        "..........eWe...",
        ".........e5W5e..",
        "..........e5e...",
        "..kkkkkkk..k....",
        ".k2222222kkk....",
        ".k1kkkkk1k1k....",
        ".k1kXzk1k1k1k...",
        ".k1kwXk1k111k...",
        ".k1kkkkk1kkkk...",
        ".kkkkkkkkk......",
        ".....k2k........",
        "....k1k1k.......",
        "...k1.k.1k......",
        "..k1..k..1k.....",
        ".k1...k...1k....",
        ".kk...k...kk....",
    ])


def floor_spot():
    """A spotlight on a stand, aimed up at the stage."""
    return sprite(2, 2, [
        "..........ooo...",
        ".........oHWHo..",
        "........kkHHHk..",
        ".......k22kkkk..",
        "......k221k.....",
        ".....k2211k.....",
        "....k2211k......",
        "....kk11k.......",
        ".....kkk........",
        "......k.........",
        "......k.........",
        "......k.........",
        ".....k2k........",
        "....k1k1k.......",
        "...k1.k.1k......",
        "...kk.k.kk......",
    ])


def velvet_rope():
    """The penthouse's velvet rope, in purple."""
    return recolor_rows(penthouse.velvet_rope(), {'S': 'u', 'R': 'P', 'T': 'Q'})


def flower_vase():
    """Roses in a gold vase."""
    return sprite(1, 2, [
        "..S..T..",
        ".STS.SS.",
        "..SiTST.",
        ".Q.iSSi.",
        "QZQ.ii..",
        ".QiI.i.I",
        "..iiIii.",
        "..hiihh.",
        "...hih..",
        "..yGGy..",
        "..GHGY..",
        "..GGGY..",
        "..yGGy..",
        "...GY...",
        "..yGGy..",
        "..yyyy..",
    ])


def gold_star():
    """A big gold star for the wall."""
    c = Canvas(16, 16)
    fill_star(c, 8.0, 8.6, 7.8, 3.2)
    c.set(5, 5, 'W')
    return sprite(2, 2, c.rows())


# --- 3 tall --------------------------------------------------------------------

def lectern():
    """The speaker's lectern: black, a gold star on its face, a microphone."""
    return sprite(2, 3, [
        "............k...",
        "...........k2k..",
        "...........k3k..",
        "..........k.k...",
        ".........k......",
        "........k.......",
        ".......k........",
        "kHHHHHHkHHHHHHHk",
        "kGGGGGGGGGGGGGGk",
        ".kyyyyyyyyyyyyk.",
        ".kjjjjjjjjjjjjk.",
        ".kjYjjjjjjjjYjk.",
        ".kjYjjjjHjjjYjk.",
        ".kjYjjjHGHjjYjk.",
        ".kjYjHHGGGHHYjk.",
        ".kjYjjGGGGYjYjk.",
        ".kjYjjGYjGYjYjk.",
        ".kjYjjYjjjYjYjk.",
        ".kjYjjjjjjjjYjk.",
        ".kjYjjjjjjjjYjk.",
        ".kjjjjjjjjjjjjk.",
        ".kyyyyyyyyyyyyk.",
        "kGGGGGGGGGGGGGGk",
        "kkkkkkkkkkkkkkkk",
    ])


def mic_stand():
    """A standing microphone."""
    return sprite(1, 3, [
        "...kk...",
        "..k35k..",
        "..k25k..",
        "..k23k..",
        "...kk...",
        "...k1...",
        "...kk...",
        "....k...",
        "....k...",
        "....k...",
        "...kk...",
        "...k2...",
        "...k1...",
        "...k1...",
        "...k1...",
        "...k1...",
        "...k1...",
        "...k1...",
        "...k1...",
        "...k1...",
        "...k1...",
        "..kk1k..",
        ".k2221k.",
        ".kkkkkk.",
    ])


def big_statuette():
    """The big golden slime, star held high, on a marble plinth."""
    c = Canvas(16, 24)
    fill_star(c, 9.5, 3.5, 3.6, 1.5)
    c.stamp(8, 6, ["GY", "GY", "GY"])     # arm up to the star
    body = [
        "...yGGGGGGGy....",
        "..yGHHGGGGGGy...",
        ".yGHHGGGGGGGGy..",
        ".GHGGGGGGGGGGY..",
        ".GHGkkGGGkkGGY..",
        ".GGGkHGGGkHGGY..",
        ".GGGGGGGGGGGGY..",
        ".GGGGGyyyGGGYY..",
        ".YGGGGGGGGGGYy..",
        "..yYYYYYYYYYy...",
    ]
    c.stamp(0, 8, body)
    c.stamp(0, 18, [
        "kkkkkkkkkkkkkk..",
        "kjpjjjjjjjjjjk..",
        "kjjpjjHGGHjjjk..",
        "kjjjpjjjjjjjjk..",
        "kjjjjpjjjjjjjk..",
        "kkkkkkkkkkkkkk..",
    ])
    return sprite(2, 3, c.rows())


def balloons():
    """Three balloons tied to a little gold weight."""
    return sprite(1, 3, [
        "...GG...",
        "..GHGY..",
        "..GGGY..",
        "uu.YYQQ.",
        "uZu.yQZQ",
        "uuuy.QQQ",
        "Puu..QQU",
        ".PP...U.",
        "..P..U..",
        "...y.U..",
        "...y.U..",
        "...yU...",
        "....yU..",
        "...yy...",
        "...y.y..",
        "....yy..",
        "....y...",
        "...y....",
        "...y....",
        "....y...",
        "....y...",
        "...kk...",
        "..kGHk..",
        "..kyYk..",
    ])


FONT = {   # 3 x 5
    'A': ["###", "#.#", "###", "#.#", "#.#"],
    'W': ["#.#", "#.#", "#.#", "###", "#.#"],
    'R': ["##.", "#.#", "##.", "#.#", "#.#"],
    'D': ["##.", "#.#", "#.#", "#.#", "##."],
    'S': ["###", "#..", "###", "..#", "###"],
}


def marquee():
    """A lit sign: AWARDS, ringed with bulbs."""
    c = Canvas(32, 16)
    for y in range(16):
        for x in range(32):
            edge = x in (0, 31) or y in (0, 15)
            rim = x in (1, 30) or y in (1, 14)
            c.set(x, y, 'k' if edge else 'Y' if rim else 'j')
    for x in range(1, 31):
        c.set(x, 1, 'G')
    for i in range(7):          # bulbs, top and bottom
        bx = 4 + i * 4
        c.set(bx, 3, 'W' if i % 2 == 0 else 'H')
        c.set(bx, 12, 'H' if i % 2 == 0 else 'W')
    for y in (6, 9):
        c.set(3, y, 'H')
        c.set(29, y, 'W')
    x = 5
    for ch in "AWARDS":
        for gy, row in enumerate(FONT[ch]):
            for gx, p in enumerate(row):
                if p == '#':
                    c.set(x + gx, 5 + gy, 'H' if gy < 2 else 'G')
        x += 4
    for x in range(5, 27):      # the letters' shadow line
        if c.get(x, 10) == 'j':
            c.set(x, 10, 'p')
    return sprite(4, 2, c.rows())


def curtain_tiles():
    """Stage curtains, as 1x1 tiles: a valance (top), the drape (repeat it
    down), its hem on the floor; each as left edge / middle / right edge.
    Returns {(col, row): 8 rows}."""
    folds = "qRSSRqrq"           # one fold, light from the left; repeats every 8 px
    tiles = {}
    for col, kind in enumerate(('left', 'mid', 'right')):
        def drape_row(y, hem=False):
            row = list(folds)
            if kind == 'left':
                row[0] = 'G'     # gold trim on the drape's inside edge
                row[1] = 'Y'
            if kind == 'right':
                row[7] = 'Y'
                row[6] = 'G'
            return ''.join(row)
        valance = [
            "YGGGGGGY",          # the rod
            "kyyyyyyk",
            drape_row(2),
            drape_row(3),
            "RSSRRSSR",
            "SqRSSRqS",
            "GYGYGYGY",          # fringe
            "y.Y.y.Y.",
        ]
        if kind == 'left':
            valance = [r[:2].replace('k', 'Y') + r[2:] if i in (2, 3) else r for i, r in enumerate(valance)]
        drape = [drape_row(y) for y in range(8)]
        hem = [drape_row(y) for y in range(5)] + [
            "RSqRSSRq",
            "rrqrrqrr",
            "........",
        ]
        if kind == 'left':
            hem[5] = "GSqRSSRq"
            hem[6] = "Yrqrrqrr"
        if kind == 'right':
            hem[5] = "RSqRSSGY"
            hem[6] = "rrqrrqYy"
        tiles[(col, 0)] = valance
        tiles[(col, 1)] = drape
        tiles[(col, 2)] = hem
    return tiles


# --- 1x1, sitting on the bottom of their cell ---------------------------------

SMALL = {
    'champagne_flute': penthouse.SMALL['champagne_flute'],
    'trophy': penthouse.SMALL['trophy'],
    'envelope': [
        "........",
        "........",
        "WWWWWWWW",
        "W6WWWW6W",
        "W66WW66W",
        "W5WSSW5W",
        "W5WSTW5W",
        "55555555",
    ],
    'clapperboard': [
        "........",
        "kWkkWkk.",
        ".kkWkkWk",
        "kkkkkkkk",
        "k111111k",
        "kW1W111k",
        "k1111W1k",
        "kkkkkkkk",
    ],
    'film_reel': [
        "..kkkk..",
        ".k2332k.",
        "k2k32k3k",
        "k33kk33k",
        "k33kk33k",
        "k3k23k2k",
        ".k2332k.",
        "..kkkk..",
    ],
    'rosette': [
        "..QZQ...",
        ".QUGUQ..",
        ".ZGHGZ..",
        ".QUGUQ..",
        "..QZQ...",
        "..U.U...",
        ".UU.UU..",
        ".U...U..",
    ],
    'top_hat': [
        "........",
        "..kkkk..",
        "..k11k..",
        "..k11k..",
        "..k11k..",
        "..uuuu..",
        "kkkkkkkk",
        ".kkkkkk.",
    ],
    'rose': [
        "........",
        "...ST...",
        "..SSTS..",
        "...SS...",
        "..i.i...",
        "...Ii...",
        "....i...",
        "...i....",
    ],
    'small_star': [
        "...H....",
        "...H....",
        "..HGG...",
        "HHGGGGY.",
        ".yGGGy..",
        "..GGGY..",
        ".GY.yG..",
        ".y...y..",
    ],
}

# name: (rows function, atlas x, atlas y, w, h, hangs from the ceiling,
#        one-way ledge: (texture row of its top, first x, last x + 1) or None)
PROPS = {
    'stage_light':    (stage_light,     0, 0, 2, 2, True, None),
    'statuette':      (statuette,       2, 0, 1, 2, False, None),
    'trophy_table':   (trophy_table,    3, 0, 3, 2, False, (7, 0, 24)),
    'press_camera':   (press_camera,    6, 0, 2, 2, False, None),
    'floor_spot':     (floor_spot,      8, 0, 2, 2, False, None),
    'velvet_rope':    (velvet_rope,    10, 0, 3, 2, False, None),
    'flower_vase':    (flower_vase,    13, 0, 1, 2, False, None),
    'gold_star':      (gold_star,      14, 0, 2, 2, False, None),
    'lectern':        (lectern,         0, 2, 2, 3, False, (7, 0, 16)),
    'mic_stand':      (mic_stand,       2, 2, 1, 3, False, None),
    'big_statuette':  (big_statuette,   3, 2, 2, 3, False, (18, 0, 14)),
    'balloons':       (balloons,        5, 2, 1, 3, False, None),
    'marquee':        (marquee,         6, 2, 4, 2, False, None),
    'stage_monitor':  (stage_monitor,   6, 4, 2, 1, False, None),
    'bunting':        (bunting,         8, 4, 2, 1, True, None),
}
for (_col, _row), _rows in curtain_tiles().items():
    _name = 'curtain_' + ('valance', 'drape', 'hem')[_row] + '_' + ('left', 'mid', 'right')[_col]
    PROPS[_name] = (lambda r=_rows: sprite(1, 1, r), 10 + _col, 2 + _row, 1, 1, False, None)
for _i, _name in enumerate(SMALL):
    PROPS[_name] = (lambda n=_name: sprite(1, 1, SMALL[n]), 13 + _i % 3, 2 + _i // 3,
                    1, 1, False, None)
PROPS_COLS, PROPS_ROWS = 16, 5


def build_props():
    img = Image.new('RGBA', (PROPS_COLS * T, PROPS_ROWS * T), (0, 0, 0, 0))
    px = img.load()
    taken = {}
    for name, (fn, ax, ay, w, h, _, _) in PROPS.items():
        for cy in range(ay, ay + h):
            for cx in range(ax, ax + w):
                assert (cx, cy) not in taken, (name, taken.get((cx, cy)))
                assert cx < PROPS_COLS and cy < PROPS_ROWS, name
                taken[(cx, cy)] = name
        rows = fn()
        assert len(rows) == h * T and all(len(r) == w * T for r in rows), name
        for y, row in enumerate(rows):
            for x, ch in enumerate(row):
                c = rgba(ch)
                if c:
                    px[ax * T + x, ay * T + y] = c
    return img


def tres_props_block():
    """The tiles of the "Award Hall Props" source in office_award_hall_tileset.tres."""
    lines = []
    for name, (fn, ax, ay, w, h, hangs, ledge) in PROPS.items():
        k = f'{ax}:{ay}'
        if (w, h) != (1, 1):
            lines.append(f'{k}/size_in_atlas = Vector2i({w}, {h})')
        lines.append(f'{k}/0 = 0')
        ox, oy = -(w - 1) * 4, (h - 1) * 4 * (-1 if hangs else 1)
        if (ox, oy) != (0, 0):
            lines.append(f'{k}/0/texture_origin = Vector2i({ox}, {oy})')
        if ledge:
            top, x0, x1 = ledge
            cy = h * T - 4          # the anchor cell's center, in texture pixels
            y0, y1 = top - cy, top - cy + 2
            a, b = x0 - 4, x1 - 4
            lines.append(f'{k}/0/physics_layer_0/polygon_0/points = PackedVector2Array('
                         f'{a}, {y0}, {b}, {y0}, {b}, {y1}, {a}, {y1})')
            lines.append(f'{k}/0/physics_layer_0/polygon_0/one_way = true')
    return '\n'.join(lines)


# =============================================================================
# The award room's set pieces
# =============================================================================

# One row of the audience, nearest the stage first. Slime size (w, h), the seat
# back (w, h), the pitch (seat to seat), and their colors: lit from the stage in
# front of them, so we see their backs dark, with a bright rim along the top;
# the nearer the camera, the darker.
#   slime ramp: rim, top, body, shade, dark       seat ramp: piping light, piping, velvet light, velvet, shade
AUDIENCE_ROWS = {
    'far':  dict(slime=(12, 11), seat=(14, 9), pitch=16,
                 slime_ramp=('A', 'J', 'I', 'i', 'h'), seat_ramp=('H', 'G', 'S', 'R', 'q')),
    'mid':  dict(slime=(17, 15), seat=(20, 13), pitch=22,
                 slime_ramp=('J', 'I', 'i', 'h', 'g'), seat_ramp=('G', 'Y', 'R', 'q', 'r')),
    'near': dict(slime=(24, 21), seat=(28, 18), pitch=31,
                 slime_ramp=('I', 'i', 'h', 'g', 'K'), seat_ramp=('Y', 'y', 'q', 'r', 'K')),
}
# The looks a seat's slime can have, one frame each (in this order):
AUDIENCE_VARIANTS = ['plain', 'tall', 'squat', 'glance', 'bow', 'kids']
SLIME_HEADROOM = 4   # px of frame above a plain slime (the tall one and the bow use it)


def slime_shape(w, h):
    """The set of (x, y) inside a w x h slime: a domed top, straight sides, a
    bottom that bulges out a little where it sits (it's jelly)."""
    dome = max(3, round(h * 0.5))
    cells = set()
    for y in range(h):
        if y < dome:
            t = 1 - (y + 0.5) / dome                 # 1 at the top, 0 where the sides start
            half = (w / 2) * (1 - t ** 2.4) ** (1 / 2.4)
        else:
            half = w / 2
        if y >= h - 2 and w >= 14:
            half = w / 2                             # (the bulge: full width to the bottom)
        for x in range(w):
            if abs(x + 0.5 - w / 2) <= half:
                cells.add((x, y))
    if w >= 10:                                      # soften the bottom corners
        cells -= {(0, h - 1), (w - 1, h - 1)}
    return cells


def slime_back(c, x0, y0, w, h, ramp, glance=False):
    """A slime seen from behind, its top-left at (x0, y0): domed, glossy, lit
    from the stage beyond it, so its top glows (the light comes through the
    jelly) and the rest of it is in its own shadow."""
    rim, top, body, shade, dark = ramp
    cells = slime_shape(w, h)

    def inside(x, y):
        return (x, y) in cells

    for (x, y) in cells:
        # depth below the top edge of this column
        d = 0
        while inside(x, y - d - 1):
            d += 1
        lower = y / h
        if d == 0:
            ch = rim
        elif d <= max(1, h // 8):
            ch = top
        elif lower < 0.62:
            ch = body
        elif lower < 0.72:
            ch = shade if (x + y) % 2 else body        # dithered into the shadow
        else:
            ch = shade
        if not inside(x + 1, y) and d > 0:
            ch = shade if lower < 0.6 else dark       # the far (right) side
        elif not inside(x - 1, y) and d > 1:
            ch = body if lower < 0.6 else shade       # the left side catches a little light
        if not inside(x, y + 1):
            ch = dark
        c.set(x0 + x, y0 + y, ch)
    # gloss: a streak following the dome on the upper left, and a dot
    if w >= 10:
        for i in range(max(2, w // 5)):
            gx = round(w * 0.22) + i
            gy = 2 + max(0, round(w * 0.22) + 1 - gx) // 2
            if inside(gx, gy) and inside(gx, gy - 1):
                c.set(x0 + gx, y0 + gy, rim)
        if w >= 17:
            c.set(x0 + round(w * 0.22) - 1, y0 + 4, rim)
            c.set(x0 + round(w * 0.22) + max(2, w // 5) + 1, y0 + 2, top)
    if glance:   # turned to look sideways: one eye shows at the right edge
        ey = y0 + max(2, round(h * 0.34))
        if w >= 20:
            c.stamp(x0 + w - 4, ey, ["KK", "KW", "KK"])
        elif w >= 15:
            c.stamp(x0 + w - 3, ey, ["K", "K"])
            c.set(x0 + w - 2, ey, 'W')
        else:
            c.set(x0 + w - 2, ey, 'K')


def audience_slimes(row):
    """One frame per look, each the pitch wide; slimes sit on the frame's bottom."""
    spec = AUDIENCE_ROWS[row]
    w, h = spec['slime']
    fw = spec['pitch']
    fh = h + SLIME_HEADROOM
    ramp = spec['slime_ramp']
    c = Canvas(fw * len(AUDIENCE_VARIANTS), fh)
    for i, kind in enumerate(AUDIENCE_VARIANTS):
        ox = i * fw
        if kind == 'tall':
            sw, sh = w - 2, h + 2
        elif kind == 'squat':
            sw, sh = w + 2, h - 2
        else:
            sw, sh = w, h
        if kind == 'kids':
            kw, kh = max(5, round(w * 0.42)), max(4, round(h * 0.45))
            gap = max(1, (fw - 2 * kw) // 3)
            for k in range(2):
                kx = ox + gap + k * (kw + gap)
                ky = fh - kh - max(1, round(h * 0.35))   # standing up on the seat
                slime_back(c, kx, ky, kw, kh, ramp, glance=(k == 1))
            continue
        sx = ox + (fw - sw) // 2
        sy = fh - sh
        slime_back(c, sx, sy, sw, sh, ramp, glance=(kind == 'glance'))
        if kind == 'bow':
            bx = sx + sw // 2 - 3 + (1 if w > 14 else 0)
            if w >= 20:
                c.stamp(bx - 1, sy - 3, ["QQ...QQ", "ZQQUQQZ", "QQ.U.QQ", ".U...U."])
            elif w >= 15:
                c.stamp(bx, sy - 2, ["QQ.QQ", "ZQUQZ", "Q...Q"])
            else:
                c.stamp(bx + 1, sy - 2, ["Q.Q", "QUQ"])
    return c


def audience_seat(row):
    """The back of one seat (the pitch wide): velvet, gold piping along the top,
    the armrests between seats a little lower."""
    spec = AUDIENCE_ROWS[row]
    sw, sh = spec['seat']
    fw = spec['pitch']
    pl, pd, vl, vb, vs = spec['seat_ramp']
    c = Canvas(fw, sh)
    x0 = (fw - sw) // 2
    r = max(2, sw // 5)
    roll = max(2, sh // 5)          # the padded roll along the top

    def corner_out(x, y, inset=0.0):
        cx = min(x, sw - 1 - x)
        return cx < r and y < r and math.hypot(r - 0.5 - cx, r - 0.5 - y) > r - 0.2 - inset

    seams = [sw // 3, sw - 1 - sw // 3] if sw >= 18 else [sw // 2]
    for y in range(sh):
        for x in range(sw):
            if corner_out(x, y):
                continue
            cx = min(x, sw - 1 - x)
            if y == 0 or corner_out(x, y, 1.1):
                ch = pl if x < sw * 0.55 else pd                 # gold piping
            elif cx == 0:
                ch = 'K'
            elif y < roll:
                ch = vl if x < sw * 0.7 else vb                  # the roll, catching light
            elif y == roll:
                ch = vs
            elif x in seams:
                ch = vs                                          # channel tufting
            elif x - 1 in seams or cx == 1 and x < sw / 2:
                ch = vl
            elif x >= sw - 2:
                ch = vs
            else:
                ch = vb
            c.set(x0 + x, y, ch)
    # armrests in the gaps either side
    arm_y = max(3, sh // 3)
    for x in list(range(0, x0)) + list(range(x0 + sw, fw)):
        c.set(x, arm_y, pd)
        for y in range(arm_y + 1, sh):
            c.set(x, y, 'K')
    return c


# --- the TV --------------------------------------------------------------------

TV_SIZE = (64, 48)
TV_SCREEN = (6, 7, 38, 28)   # x, y, w, h of the hole in the casing


def tv():
    """A big old wood-grain TV, hung from two gold rings."""
    W, H = TV_SIZE
    sx, sy, sw, sh = TV_SCREEN
    c = Canvas(W, H)
    rng = random.Random(11)
    grain = set()                     # dark streaks along the wood
    for y in range(6, H - 3):
        x = rng.randrange(-6, 4)
        while x < W:
            run = rng.randrange(3, 10)
            if rng.random() < 0.55:
                for i in range(run):
                    grain.add((x + i, y))
            x += run + rng.randrange(2, 9)
    # casing
    for y in range(4, H):
        for x in range(W):
            cx = min(x, W - 1 - x)
            cy = min(y - 4, H - 1 - y)
            if cx < 3 and cy < 3 and math.hypot(2.5 - cx, 2.5 - cy) > 2.9:
                continue
            outer = cx == 0 or cy == 0 or (cx < 3 and cy < 3 and math.hypot(2.5 - cx, 2.5 - cy) > 1.9)
            if outer:
                ch = 'k'
            elif y == 5:
                ch = 'm'
            elif y >= H - 3:
                ch = 'n'
            else:
                ch = 'n' if (x, y) in grain else 'N'
                if (x, y - 1) in grain and (x, y) not in grain and y % 3 == 0:
                    ch = 'm'              # a lighter edge on some streaks
            c.set(x, y, ch)
    # the bezel around the screen
    for y in range(sy - 3, sy + sh + 3):
        for x in range(sx - 3, sx + sw + 3):
            dx = max(sx - x, x - (sx + sw - 1), 0)
            dy = max(sy - y, y - (sy + sh - 1), 0)
            ring = max(dx, dy)
            if ring == 3:
                c.set(x, y, 'k')
            elif ring == 2:
                c.set(x, y, '2' if (x < sx or y < sy) else '1')
            elif ring == 1:
                c.set(x, y, 'K')
    # the screen: a hole with rounded corners, a little glare on the glass
    r = 4
    for y in range(sh):
        for x in range(sw):
            cx = min(x, sw - 1 - x)
            cy = min(y, sh - 1 - y)
            if cx < r and cy < r and math.hypot(r - 0.5 - cx, r - 0.5 - cy) > r - 0.3:
                c.set(sx + x, sy + y, 'K')
            else:
                c.p[sy + y][sx + x] = '.'
    for i in range(7):
        c.set(sx + 3 + i, sy + 2, 's')
    for i in range(3):
        c.set(sx + 2, sy + 3 + i, 's')
    c.set(sx + 3, sy + 3, 'd')
    for i in range(5):                # a long diagonal reflection
        c.set(sx + sw - 9 + i, sy + sh - 4 - i, 's')
    # the side panel: two knobs, a speaker grille
    px0 = sx + sw + 5
    for kx, ky in ((px0 + 4, 12), (px0 + 4, 21)):
        c.stamp(kx - 3, ky - 3, [
            ".kkkk.",
            "k5WW5k",
            "k5W55k",
            "k3553k",
            "k2332k",
            ".kkkk.",
        ])
    for y in (30, 32, 34, 36, 38):
        for x in range(px0, px0 + 9):
            c.set(x, y, 'K')
    c.set(px0 + 7, 9, 'S')            # the power light (off: dark red)
    # where the cables hook on
    for hx in (12, W - 13):
        c.stamp(hx - 2, 0, [".GH.", "G..Y", "y..Y", ".yy."])
    return c


def tv_static(seed=7):
    """4 frames of snow, the size of the screen, side by side."""
    sx, sy, sw, sh = TV_SCREEN
    rng = random.Random(seed)
    greys = ['K', 'k', 'j', '1', '2', '3', '4', '5', '6', 'W']
    c = Canvas(sw * 4, sh)
    for f in range(4):
        band = rng.randrange(sh)
        for y in range(sh):
            row_bias = 2 if abs(y - band) < 3 else (1 if y % 2 == 0 else 0)
            for x in range(sw):
                v = rng.random() ** 1.3 * (len(greys) - 3) + row_bias
                c.set(f * sw + x, y, greys[min(len(greys) - 1, int(v))])
    return c


def sunburst(radius=72):
    """The deco sunburst behind the stage: rays rising from a gold sun."""
    W, H = radius * 2, radius
    c = Canvas(W, H)
    cx, cy = radius, radius
    rays = 18
    for y in range(H):
        for x in range(W):
            dx, dy = x + 0.5 - cx, y + 0.5 - cy
            d = math.hypot(dx, dy)
            if d > radius:
                continue
            a = math.atan2(-dy, dx)                    # 0 .. pi, across the top
            ray = int(a / math.pi * rays)
            if d > radius - 1:
                ch = 'y'
            elif d > radius - 2:
                ch = 'K'
            elif d > radius - 4:
                ch = 'Y'
            elif d > radius - 5:
                ch = 'K'
            elif d < 15:
                ch = 'H' if d < 11 and dx < 0 and dy < -4 else 'G' if d < 13 else 'Y'
            elif d < 17:
                ch = 'K'
            elif abs(d - 44) < 0.6:
                ch = 'y'                              # a ring partway out
            else:
                ch = 'P' if ray % 2 == 0 else 'p'
                frac = a / math.pi * rays - ray
                if frac < 0.08 or frac > 0.92:
                    ch = 'y' if d > 20 else ch        # a gold line between rays
            c.set(x, y, ch)
    return c


def spot_cone(w_top=10, w_bottom=60, height=130):
    """A spotlight's beam: two soft layers, warm, see-through; a pool of light
    at the bottom where it hits the stage."""
    W = w_bottom + 8
    img = Image.new('RGBA', (W, height + 6), (0, 0, 0, 0))
    px = img.load()
    cx = W / 2
    for y in range(height):
        t = y / (height - 1)
        half_outer = (w_top + (w_bottom - w_top) * t) / 2
        half_inner = half_outer * 0.62
        for x in range(W):
            d = abs(x + 0.5 - cx)
            if d <= half_inner:
                px[x, y] = (232, 193, 112, 44)
            elif d <= half_outer:
                px[x, y] = (232, 193, 112, 24)
    for y in range(6):                                  # the pool on the floor
        for x in range(W):
            nx = (x + 0.5 - cx) / (W / 2)
            ny = (y - 0.5) / 6
            if nx * nx + ny * ny <= 1:
                px[x, height + y] = (232, 193, 112, 60 if nx * nx + ny * ny < 0.45 else 34)
    return img


def build_sprites(out_dir):
    os.makedirs(out_dir, exist_ok=True)
    for row in AUDIENCE_ROWS:
        to_image(audience_slimes(row).rows()).save(os.path.join(out_dir, f'audience_{row}_slimes.png'))
        to_image(audience_seat(row).rows()).save(os.path.join(out_dir, f'audience_{row}_seat.png'))
    to_image(tv().rows()).save(os.path.join(out_dir, 'tv.png'))
    to_image(tv_static().rows()).save(os.path.join(out_dir, 'tv_static.png'))
    to_image(sunburst().rows()).save(os.path.join(out_dir, 'sunburst.png'))
    spot_cone().save(os.path.join(out_dir, 'spot_cone.png'))


# =============================================================================
# Preview: a mock stage
# =============================================================================

def preview(fg, bg, props, path, sprites_dir):
    random.seed(3)
    CW, CH = 50, 28
    room = [[False] * CW for _ in range(CH)]

    def fill(x0, y0, x1, y1):
        for y in range(y0, y1):
            for x in range(x0, x1):
                room[y][x] = True
    fill(0, 0, CW, 2)
    fill(0, 0, 2, 17)
    fill(CW - 2, 0, CW, 17)
    fill(0, 21, CW, CH)          # the stage
    fill(36, 12, 41, 14)         # a floating block
    fill(8, 6, 9, 10)            # a 1-thick pillar

    def solid(x, y):
        if x < 0 or y < 0 or x >= CW or y >= CH:
            return True
        return room[y][x]

    img = Image.new('RGBA', (CW * T, CH * T), (0, 0, 0, 255))

    def blit(atlas, ax, ay, cx, cy, w=1, h=1, transpose=False):
        tile = atlas.crop((ax * T, ay * T, (ax + w) * T, (ay + h) * T))
        if transpose:
            tile = tile.transpose(Image.Transpose.TRANSPOSE)
        img.alpha_composite(tile, (cx * T, cy * T))

    for y in range(CH):
        for x in range(CW):
            tile = (0, 0) if random.random() < 0.75 else (random.randint(1, 3), 0)
            if not solid(x, y) and solid(x, y - 1):
                tile = (0, 1)
            elif not solid(x, y) and solid(x, y + 1) and y == 20:
                tile = (3, 1)
            blit(bg, *tile, x, y)
    for x in (4, 45):
        blit(bg, 3, 2, x, 8)
    blit(bg, 0, 3, 11, 9, 2, 1)
    for y in range(10, 20):
        blit(bg, 0, 4, 11, y, 2, 1)
    blit(bg, 0, 5, 11, 20, 2, 1)
    sun = Image.open(os.path.join(sprites_dir, 'sunburst.png'))
    img.alpha_composite(sun, (200 - sun.width // 2, 168 - sun.height))
    for y in range(CH):
        for x in range(CW):
            if room[y][x]:
                (ax, ay), tr = autotile_cell(solid, x, y)
                blit(fg, ax, ay, x, y, transpose=tr)
    for x, t in ((3, 4), (4, 5), (5, 6)):
        blit(fg, t, 5, x, 13)
    blit(fg, 6, 4, 42, 20)
    for y in range(3, 12):
        blit(fg, 0, 5, 30, y)
    # curtains either side of the stage, a valance between
    for x in range(14, 36):
        blit(props, 11, 2, x, 2)
    for side, xs in (('L', (14, 15)), ('R', (34, 35))):
        for i, x in enumerate(xs):
            col = 11 if (side == 'L' and i == 0) or (side == 'R' and i == 1) else (12 if side == 'L' else 10)
            blit(props, 10 if side == 'L' and i == 0 else 11, 2, x, 2)
            for y in range(3, 20):
                blit(props, col, 3, x, y)
            blit(props, col, 4, x, 20)
    place = {
        'stage_light': [(18, 2), (30, 2)], 'bunting': [(3, 2), (5, 2)],
        'lectern': [(27, 20)], 'mic_stand': [(20, 20)], 'statuette': [(26, 18)],
        'big_statuette': [(43, 18)], 'balloons': [(40, 20)], 'trophy_table': [(4, 20)],
        'press_camera': [(9, 20)], 'floor_spot': [(32, 20)], 'velvet_rope': [(36, 20)],
        'flower_vase': [(39, 20)], 'gold_star': [(23, 9)], 'marquee': [(3, 5)],
        'stage_monitor': [(22, 20)],
        'champagne_flute': [(4, 18)], 'trophy': [(5, 18)], 'envelope': [(6, 18)],
        'clapperboard': [(7, 18)], 'film_reel': [(44, 13)], 'rosette': [(45, 13)],
        'top_hat': [(46, 13)], 'rose': [(37, 11)], 'small_star': [(38, 11)],
    }
    for name, spots in place.items():
        _, ax, ay, w, h, hangs, _ = PROPS[name]
        for cx, cy in spots:
            blit(props, ax, ay, cx, cy - (0 if hangs else h - 1), w, h)
    cone = Image.open(os.path.join(sprites_dir, 'spot_cone.png'))
    img.alpha_composite(cone, (200 - cone.width // 2, 16))
    tvimg = Image.open(os.path.join(sprites_dir, 'tv.png'))
    static = Image.open(os.path.join(sprites_dir, 'tv_static.png'))
    sx, sy, sw, sh = TV_SCREEN
    tv_at = (200 - tvimg.width // 2, 48)
    img.alpha_composite(static.crop((0, 0, sw, sh)), (tv_at[0] + sx, tv_at[1] + sy))
    img.alpha_composite(tvimg, tv_at)
    from PIL import ImageDraw
    d = ImageDraw.Draw(img)
    for hx in (12, tvimg.width - 13):
        d.line([(tv_at[0] + hx, 16), (tv_at[0] + hx, tv_at[1])], fill=PAL['k'])
    dad = Image.open(os.path.join(ROOT, 'assets', 'sprites', 'characters', 'dad.png')).crop((0, 0, 12, 12))
    img.alpha_composite(dad, (194, 156))
    # the audience, risen
    for row, top in (('far', 178), ('mid', 192), ('near', 207)):
        spec = AUDIENCE_ROWS[row]
        slimes = Image.open(os.path.join(sprites_dir, f'audience_{row}_slimes.png'))
        seat = Image.open(os.path.join(sprites_dir, f'audience_{row}_seat.png'))
        fw, fh = spec['pitch'], slimes.height
        sink = round(spec['slime'][1] * 0.45)
        rng = random.Random(row)
        x = -rng.randrange(fw)
        while x < img.width:
            v = rng.choice([0, 0, 0, 1, 2, 3, 4, 5])
            img.alpha_composite(slimes.crop((v * fw, 0, v * fw + fw, fh)), (x, top - fh + sink))
            d.rectangle([x, top + seat.height - 1, x + fw - 1, img.height], fill=PAL['K'])
            img.alpha_composite(seat, (x, top))
            x += fw
    big = img.resize((img.width * 3, img.height * 3), Image.NEAREST)
    big.save(path)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--preview', help='also render a mock stage to this PNG')
    ap.add_argument('--tres', action='store_true', help='print the props atlas tiles for the .tres')
    args = ap.parse_args()
    if args.tres:
        print(tres_props_block())
        return
    fg = build_foreground(os.path.join(TILES, 'lobby.png'))
    fg.save(os.path.join(TILES, 'award_hall.png'))
    bg = build_background()
    bg.save(os.path.join(TILES, 'award_hall_background.png'))
    props = build_props()
    props.save(os.path.join(TILES, 'award_hall_props.png'))
    build_sprites(SPRITES)
    print('wrote award_hall.png, award_hall_background.png, award_hall_props.png to', TILES)
    print('wrote the award room sprites to', SPRITES)
    if args.preview:
        preview(fg, bg, props, args.preview, SPRITES)
        print('preview ->', args.preview)


if __name__ == '__main__':
    main()
