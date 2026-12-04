"""Builds the penthouse's red-and-gold art (the next four floors of the tower):

  assets/tile sets/office/penthouse.png        source 0 ("Foreground") of
                                               office_penthouse_tileset.tres
  assets/tile sets/office/penthouse_props.png  source 3 ("Penthouse Props")

The background (source 1) comes from office_backgrounds.py, theme "penthouse".

Run: python3 penthouse.py            (needs Pillow)
     python3 penthouse.py --preview out.png   also renders a mock room

Foreground: same layout as every office theme (see scripts/tiles/metal_autotile.gd),
traced from office/lobby.png so the shapes stay identical: the block's frame
becomes gilded molding, its inside red carpet. The thin platforms, the pole
(grid / plus), the breakable block and the "water" (champagne here) get the
same treatment; spikes stay as they are so hazards read the same on every floor.

Props: 8x8 cells, 16 x 8 of them. Each prop is anchored at its bottom-left
cell (the chandelier at its top-left, it hangs from the ceiling); PROPS below
lists where each one is, and which ones have a one-way ledge on top.
"""
import argparse
import os
import random
import sys
from PIL import Image

T = 8
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', '..', 'assets', 'tile sets', 'office')

# --- Apollo palette (art/apollo.gpl), one character per color ----------------
PAL = {
    'K': (9, 10, 20), 'k': (16, 20, 31), 'j': (21, 29, 40),
    '1': (32, 46, 55), '2': (57, 74, 80), '3': (87, 114, 119), '4': (129, 151, 150),
    '5': (168, 181, 178), '6': (199, 207, 204), 'W': (235, 237, 233),
    'b': (52, 28, 39), 'B': (96, 44, 44), 'y': (136, 75, 43), 'Y': (190, 119, 43),
    'G': (222, 158, 65), 'H': (232, 193, 112),
    'n': (77, 43, 50), 'N': (122, 72, 65), 'm': (173, 119, 87), 'M': (192, 148, 115),
    'l': (215, 181, 148), 'c': (231, 213, 179),
    'r': (36, 21, 39), 'q': (65, 29, 49), 'R': (117, 36, 56), 'S': (165, 48, 48),
    'T': (207, 87, 60), 'O': (218, 134, 62),
    'g': (25, 51, 45), 'h': (37, 86, 46), 'i': (70, 130, 50), 'I': (117, 167, 67),
    'J': (168, 202, 88),
    'v': (23, 32, 56), 'V': (37, 58, 94), 'w': (60, 94, 139), 'x': (79, 143, 186),
    'X': (115, 190, 211), 'z': (164, 221, 219),
    'p': (30, 29, 57), 'P': (64, 39, 81), 'u': (122, 54, 123),
}
# See-through colors: glass
ALPHA = {
    'e': (235, 237, 233, 150),   # glass edge / highlight
    'f': (164, 221, 219, 60),    # glass body
}


def rgba(ch):
    if ch == '.' or ch == ' ':
        return None
    if ch in ALPHA:
        return ALPHA[ch]
    return PAL[ch] + (255,)


# =============================================================================
# Foreground
# =============================================================================

GOLD_LIT = ['G', 'H', 'y']     # top & left side of the frame: outside -> in
GOLD_SHADE = ['Y', 'G', 'y']   # bottom & right side (kept apart from top/left
                               # in a way transposing swaps cleanly: the 1-thick
                               # pillar pieces are reused transposed)


def carpet_fg(x, y):
    """Red carpet inside the blocks. Period 8, so every tile lines up."""
    x %= T
    y %= T
    if (x, y) in ((4, 4),):
        return 'Y'                      # gold stud in each diamond
    if (x + y) % 8 == 0 or (x - y) % 8 == 0:
        return 'q'                      # diamond lattice
    if (x + y) % 8 == 1 or (x - y) % 8 == 1:
        return 'S'                      # lit edge of the lattice
    return 'R'


# Lobby template colors
L_OUTER = (168, 181, 178, 255)   # sl4: frame, outer 2 px
L_INNER = (129, 151, 150, 255)   # sl3: frame inner line / scuffs
L_DARK = (16, 20, 31, 255)       # ink1: scuffs
FRAME = (L_OUTER, L_INNER, L_DARK)


def frame_color(side_lit, band, template):
    ramp = GOLD_LIT if side_lit else GOLD_SHADE
    if band >= 2:
        return ramp[2]
    if template == L_DARK:
        return 'y'           # seam in the gilding
    if template == L_INNER:
        return 'Y'
    return ramp[band]


def build_foreground(template_path):
    src = Image.open(template_path).convert('RGBA')
    out = src.copy()
    px = out.load()
    W, H = src.size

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
                    put(x, y, carpet_fg(x, y))
                    continue
                d = {'t': y - y0, 'l': x - x0, 'b': y1 - y, 'r': x1 - x}
                side = min(d, key=lambda k: (d[k], 'tlbr'.index(k)))
                put(x, y, frame_color(side in 'tl', d[side], c))

    # --- Inner corners (notches): the frames of two neighbors meet ----------
    # tile origin, corner pixel (local), vertical-facing side lit?, horizontal lit?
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
                    put(x, y, carpet_fg(x, y))
                    continue
                dv, dh = abs(ly - cy), abs(lx - cx)
                if dv >= dh:
                    put(x, y, frame_color(v_lit, dv, c))
                else:
                    put(x, y, frame_color(h_lit, dh, c))

    # --- Everything else: recolor by template color -------------------------
    def recolor(box, mapping):
        x0, y0, x1, y1 = box
        for y in range(y0, y1):
            for x in range(x0, x1):
                c = src.getpixel((x, y))
                key = c[:3]
                if c[3] == 0 or key not in mapping:
                    continue
                m = mapping[key]
                if isinstance(m, str):
                    px[x, y] = PAL[m] + (c[3],)
                else:
                    px[x, y] = m
    # Thin one-way platforms (4..6, 5): a gilded ledge with a red inlay
    recolor((32, 40, 56, 48), {
        (168, 181, 178): 'G',   # top
        (129, 151, 150): 'Y',
        (16, 20, 31): 'b',
    })
    for x in range(32, 56):     # bright lip and red inlay along the ledge
        if src.getpixel((x, 40))[:3] == (168, 181, 178):
            put(x, 40, 'H')
        if src.getpixel((x, 42))[:3] == (129, 151, 150):
            put(x, 42, 'S')
    # Pole: grid (6,3) and plus (6,2), brass
    recolor((48, 16, 56, 32), {
        (235, 237, 233): 'H',
        (168, 181, 178): 'Y',
        (16, 20, 31): 'b',
    })
    # Breakable (6,4): red lacquer box, gilded rim
    recolor((48, 32, 56, 40), {
        (129, 151, 150): 'G',
        (87, 114, 119): 'S',
        (57, 74, 80): 'R',
        (16, 20, 31): 'b',
    })
    # "Water" (0..3, 5), 4 animation frames: a fall of champagne
    recolor((0, 40, 32, 48), {
        (57, 74, 80): (190, 119, 43, 230),
        (115, 190, 211): (222, 158, 65, 185),
    })
    for y in range(40, 48):     # the shimmer that moves from frame to frame
        for x in range(0, 32):
            c = src.getpixel((x, y))
            if c[:3] == (235, 237, 233) and c[3]:
                px[x, y] = (232, 193, 112, min(255, c[3] + 90))
    for f in range(4):          # rising bubbles, a different spot each frame
        for bx, by in ((2, 6), (6, 2), (3, 4)):
            x, y = f * T + (bx + f) % T, 40 + (by - 2 * f) % T
            px[x, y] = PAL['W'] + (230,)
    return out


# =============================================================================
# Props
# =============================================================================

class Canvas:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.p = [['.'] * w for _ in range(h)]

    def set(self, x, y, ch):
        if 0 <= x < self.w and 0 <= y < self.h and ch != '.':
            self.p[y][x] = ch

    def get(self, x, y):
        return self.p[y][x]

    def stamp(self, x0, y0, rows):
        for dy, row in enumerate(rows):
            for dx, ch in enumerate(row):
                self.set(x0 + dx, y0 + dy, ch)
        return self

    def rows(self):
        return [''.join(r) for r in self.p]


def mirror(half_rows, odd_center=False):
    """Left half -> whole sprite (the right half is the left one flipped)."""
    out = []
    for r in half_rows:
        right = r[::-1]
        out.append(r + (right[1:] if odd_center else right))
    return out


def sprite(w, h, rows):
    assert len(rows) == h * T, (len(rows), h)
    for r in rows:
        assert len(r) == w * T, (r, len(r), w)
    return rows


# --- 2 tall ------------------------------------------------------------------

def chandelier():
    return sprite(3, 2, mirror([
        "...........y",
        "...........G",
        "...........y",
        "..........yG",
        "..O....O..yH",
        "..H....H...G",
        "..c....c..yG",
        "..c....c.yGH",
        ".YGY..YGY.YG",
        "..Y....Y.yYG",
        "..YGGGGGGGGH",
        "...yYYYYYYYG",
        "...z..z...yY",
        "...W..z....Y",
        "...z..X....z",
        "...........W",
    ]))


def executive_desk():
    c = Canvas(32, 16)
    c.stamp(0, 6, [
        "kHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHk",
        "kYYYYYYYYYYYYYYYYYYYYYYYYYYYYYYk",
        ".kNNNNNNNNkbbbbbbbbbbkNNNNNNNNk.",
        ".kBBBGGBBBkbRRRRRRRRbkBBBGGBBBk.",
        ".kBBBBBBBBkbRGGGGGGRbkBBBBBBBBk.",
        ".kbbbbbbbbkbRRRRRRRRbkbbbbbbbbk.",
        ".kBBBGGBBBkbRRRRRRRRbkBBBGGBBBk.",
        ".kBBBBBBBBkbbbbbbbbbbkBBBBBBBBk.",
        ".kGG" + "k" * 24 + "GGk.",
    ])
    c.stamp(1, 0, [            # banker's lamp
        ".hhhhh.",
        "hiIJIih",
        "hhhhhhh",
        ".c.G.c.",
        "...Y...",
        ".yGGGy.",
    ])
    c.stamp(10, 4, ["6WWWW", "55555"])            # papers
    c.stamp(16, 4, [".HHHHH.", "yGGGGGy"])         # nameplate
    c.stamp(24, 0, [           # wine glass
        "e...e",
        "eTSSe",
        ".eSe.",
        "..e..",
        "..e..",
        ".eee.",
    ])
    c.stamp(28, 0, [".S.", ".h.", "ihh", "ccc", "cSc", "hhg"])   # bottle
    return sprite(4, 2, c.rows())


def executive_chair():
    return sprite(2, 2, mirror([
        "...kkkkk",
        "..kSTTSS",
        "..kSSRSS",
        "..kSRSSS",
        "..kSSSRS",
        "kkkSRSSS",
        "kSTkSSRS",
        "kSSkSSSS",
        "kGSkRRRR",
        "kSSSTTTT",
        "kGSSSSSS",
        "kSSSSSSS",
        "kRRRRRRR",
        ".kkkkkkk",
        "..Gk....",
        "..Yk....",
    ]))


def globe():
    c = Canvas(16, 16)
    cx, cy, r = 7.5, 6.5, 5.2
    land = {  # rough continents, in globe-local pixels
        (5, 3), (6, 3), (5, 4), (6, 4), (7, 4), (4, 5), (5, 5), (6, 5), (6, 6),
        (6, 7), (7, 7), (7, 8), (10, 4), (10, 5), (11, 5), (9, 6), (10, 6),
        (11, 6), (10, 7), (10, 8), (9, 9), (4, 8), (5, 9),
    }
    for y in range(16):
        for x in range(16):
            d = ((x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2) ** 0.5
            if d <= r:
                lit = (x - cx) + (y - cy) < -2.5
                dark = (x - cx) + (y - cy) > 3
                if (x, y) in land:
                    ch = 'J' if lit else 'h' if dark else 'i'
                else:
                    ch = 'X' if lit else 'w' if dark else 'x'
                c.set(x, y, ch)
            elif d <= r + 1:
                c.set(x, y, 'k')
    for y in range(1, 13):   # brass meridian ring, round the right side
        dy = y + 0.5 - cy
        x = int(round(cx + (max(0.0, (r + 1.6) ** 2 - dy * dy)) ** 0.5 - 0.5))
        c.set(x, y, 'G' if y < 7 else 'Y')
    c.set(7, 0, 'y'); c.set(8, 0, 'G')
    c.stamp(0, 12, [
        ".......GY.......",
        "......yGGy......",
        ".....yGHGGy.....",
        "....yGy..yGy....",
    ])
    return sprite(2, 2, c.rows())


def bar_cart():
    c = Canvas(24, 16)
    for y in range(3, 14):
        c.set(2, y, 'G')
    for y in range(6, 14):
        c.set(21, y, 'Y')
    c.stamp(0, 3, ["yGG", "G..", "yG."])          # handle
    for x in range(2, 22):
        c.set(x, 7, 'H'); c.set(x, 8, 'y')
        c.set(x, 12, 'G'); c.set(x, 13, 'y')
    c.stamp(2, 14, ["kYk", ".k."])
    c.stamp(19, 14, ["kYk", ".k."])
    c.stamp(5, 0, [".G.", ".h.", ".h.", "ihh", "ccc", "hSh", "hhg"])     # champagne
    c.stamp(9, 2, [".ee.", ".ee.", "eOOe", "eOYe", "eYYe"])               # decanter
    c.stamp(14, 1, [".S.", ".b.", "bbb", "bcb", "bSb", "bbb"])            # red wine
    c.stamp(18, 3, ["e.e", "eSe", ".e.", "eee"])                          # glass
    c.stamp(5, 9, ["e.e", "eOe", "eee"])                                  # tumblers
    c.stamp(9, 9, ["e.e", "eOe", "eee"])
    c.stamp(13, 9, [".zWh.", "HHHHH", "yGGGY"])                           # ice bucket
    return sprite(3, 2, c.rows())


def champagne_tower():
    c = Canvas(16, 16)
    coupe = ["HHH", "eGe", ".e.", "eee"]
    for tier in range(4):                 # 0 = bottom
        y = 12 - tier * 4
        for i in range(4 - tier):
            c.stamp(tier * 2 + i * 4, y, coupe)
    for x, y in ((3, 13), (7, 13), (11, 13), (5, 9), (9, 9), (7, 5)):
        c.set(x, y, 'G')                  # champagne spilling over
        c.set(x, y + 1, 'Y')
    for x, y in ((7, 0), (2, 11), (13, 11)):
        c.set(x, y, 'W')                  # sparkle
    return sprite(2, 2, c.rows())


# --- 3 tall ------------------------------------------------------------------

def grandfather_clock():
    return sprite(1, 3, [
        "...GG...",
        "..yHGy..",
        ".kNNNNk.",
        "kBBBBBBk",
        "kBGGGGBk",
        "kGccccGk",
        "kGckkcGk",
        "kGcckcGk",
        "kBGGGGBk",
        "kBBBBBBk",
        "kBnnnnBk",
        "kBnYnnBk",
        "kBnYnnBk",
        "kBnYnnBk",
        "kBnYnnBk",
        "kBnGHnBk",
        "kBnYGnBk",
        "kBnnnnBk",
        "kBBBBBBk",
        "kNNNNNNk",
        "kBBBBBBk",
        "kBBGGBBk",
        "kkkkkkkk",
        ".yk..ky.",
    ])


def bookshelf():
    c = Canvas(16, 24)
    for y in range(24):
        for x in range(16):
            edge = x in (0, 15) or y in (0, 23)
            side = x in (1, 14) or y in (1, 2, 22)
            c.set(x, y, 'k' if edge else 'B' if side else 'b')
    for x in range(1, 15):
        c.set(x, 1, 'N')
    for y in (9, 16):                     # shelves
        for x in range(2, 14):
            c.set(x, y, 'N')
            c.set(x, y + 1 if y + 1 < 22 else y, 'B')
    shelves = [   # (bottom row, [(color, height, gold band row from top or -1)])
        (8, [('S', 5, 1), ('R', 6, 1), ('S', 5, 1), ('y', 6, 2), ('h', 5, 1), ('i', 4, -1), None,
             None, 'trophy']),
        (15, [('N', 4, 1), ('B', 5, 1), None, ('S', 5, 2), ('S', 5, 2), ('R', 5, 2), ('c', 4, -1),
              ('h', 5, 1), ('R', 4, 1), ('y', 5, 1)]),
        (21, ['bust', None, None, None, ('y', 4, 1), ('R', 4, 1), ('S', 4, 1), ('h', 4, 1),
              ('N', 4, 1), ('B', 4, 1)]),
    ]
    for bottom, books in shelves:
        x = 2
        for b in books:
            if b == 'trophy':
                c.stamp(x - 1, bottom - 4, ["GHG", ".G.", ".Y.", "yGy", ".Y."][:5])
            elif b == 'bust':
                c.stamp(x, bottom - 4, [".HG.", ".GY.", "GGGY", "yYYy"])
            elif b:
                col, hgt, band = b
                for y in range(bottom - hgt + 1, bottom + 1):
                    c.set(x, y, col)
                if band >= 0:
                    c.set(x, bottom - hgt + 1 + band, 'G')
            x += 1
    return sprite(2, 3, c.rows())


def wine_rack():
    c = Canvas(16, 24)
    for y in range(24):
        for x in range(16):
            edge = x in (0, 15) or y in (0, 23)
            c.set(x, y, 'k' if edge else 'B')
    for x in range(1, 15):
        c.set(x, 1, 'N')
    bottles = ['h', 'R', 'h', 'R', 'h', 'h', 'h', 'R', 'h', 'R', 'h', 'R', 'h', 'h', 'R']
    i = 0
    for row in range(5):
        for col in range(3):
            x0, y0 = 2 + col * 4, 2 + row * 4
            for y in range(y0, y0 + 4):
                for x in range(x0, x0 + 4):
                    c.set(x, y, 'b')
            for x in range(x0, x0 + 4):
                c.set(x, y0 + 3, 'n')     # cubby floor
            bc = bottles[i]
            dark = 'g' if bc == 'h' else 'r'
            c.stamp(x0 + 1, y0, [bc + bc, bc + dark])
            if (row + col) % 3 == 0:
                c.set(x0 + 1, y0, 'G')    # foil
            elif bc == 'h':
                c.set(x0 + 1, y0, 'I')
            else:
                c.set(x0 + 1, y0, 'S')
            i += 1
    for x in range(1, 15):
        c.set(x, 22, 'N')
    return sprite(2, 3, c.rows())


def topiary():
    return sprite(1, 3, [
        "..hhhh..",
        ".hiIIih.",
        ".hiJIih.",
        ".hiiiih.",
        "..hhhh..",
        "...nN...",
        "...nN...",
        ".hhhhhh.",
        "hiiIJIih",
        "hiIJIiih",
        "hiiIiiih",
        "hiiiiihh",
        "ghiiihhg",
        ".gghhgg.",
        "...nN...",
        "...nN...",
        "..nnNN..",
        "kHHHHHHk",
        ".kGGGYk.",
        ".kGGYYk.",
        "..kGYk..",
        "...GY...",
        "..yGGy..",
        ".yYYYYy.",
    ])


# --- wide ---------------------------------------------------------------------

def grand_piano():
    c = Canvas(32, 16)
    for x in range(13, 31):                        # raised lid, gold harp under it
        top = round(5 - (x - 13) * 5 / 17)
        c.set(x, top, '3')
        c.set(x, top + 1, 'j')
        for y in range(top + 2, 6):
            c.set(x, y, 'Y' if (x + y) % 2 else 'y')
    for y in range(2, 6):                          # lid prop
        c.set(27, y, 'G')
    c.stamp(5, 3, ["kkk", "k3k", ".k."])            # music stand
    for x in range(1, 31):                         # case
        c.set(x, 6, '2' if x < 13 else 'j')
        for y in range(7, 10):
            c.set(x, y, 'K')
        c.set(x, 10, 'k')
    for y in range(7, 10):
        c.set(31, y, 'K')
    c.set(0, 6, 'K'); c.set(0, 7, 'K'); c.set(0, 8, 'K'); c.set(0, 9, 'K')
    for x in range(1, 13):                         # keyboard
        c.set(x, 8, 'W')
        c.set(x, 7, 'K' if x % 7 in (2, 4, 0) else 'W')
        c.set(x, 9, '1')
    for x in range(14, 30):                        # gold trim along the case
        c.set(x, 8, 'y')
    c.set(30, 6, '.'); c.set(30, 10, '.')
    for lx in (2, 15, 28):                         # legs
        c.stamp(lx, 11, ["G", "G", "Y", "Y", "y"])
    c.stamp(7, 11, ["Y", "Y", "G", "yG"])           # pedals
    return sprite(4, 2, c.rows())


def sofa():
    return sprite(3, 2, mirror([
        "............",
        "............",
        "...kkkkkkkkk",
        "..kSSSSSSSSS",
        "..kSRSSRSSRS",
        ".kkSSSSSSSSS",
        "kTSkSRSSRSSR",
        "kSSkSSSSSSSS",
        "kSSkRRRRRRRR",
        "kSSSTTTTTTTk",
        "kGSSSSSSSSSk",
        "kRSSSSSSSSSk",
        "kRRRRRRRRRRR",
        ".kkkkkkkkkkk",
        "..Gy........",
        "..Y.........",
    ]))


def portrait():
    p = [
        "qqqqqqqqqq",
        "qqqqbbqqqq",
        "qqqbbbbqqq",
        "qqqMMMmqqq",
        "qqqMMMmqqq",
        "qqqqmmqqqq",
        "qqkkWWkkqq",
        "qkkjWSjkkq",
        "qkjjjSjjkq",
        "kkjjjSjjjk",
    ]
    return sprite(2, 2, [
        ".yGGGGGGGGGGGGy.",
        "yGHHHHHHHHHHHHGy",
        "GHkkkkkkkkkkkkYG",
    ] + ["GHk" + r + "kYG" for r in p] + [
        "GHkkkkkkkkkkkkYG",
        "yGYYYYYYYYYYYYGy",
        ".yyyyyyyyyyyyyy.",
    ])


def safe():
    return sprite(2, 2, [
        "................",
        ".kkkkkkkkkkkkkk.",
        ".k333333333333k.",
        ".k222222222222k.",
        ".k2kkkkkkkkkk2k.",
        ".kGk11111111k2k.",
        ".k2k1yGGy111k2k.",
        ".k2k1GHkG1Y1k2k.",
        ".kGk1GkkG1Y1k2k.",
        ".k2k1yGGy1Y1k2k.",
        ".k2k11111111k2k.",
        ".kGk11111111k2k.",
        ".k2kkkkkkkkkk2k.",
        ".k222222222222k.",
        ".kkkkkkkkkkkkkk.",
        "..yG........Gy..",
    ])


def velvet_rope():
    c = Canvas(24, 16)
    for px0 in (1, 20):
        c.stamp(px0, 2, [".GH", ".YG"])
        for y in range(4, 13):
            c.set(px0 + 1, y, 'G')
            c.set(px0 + 2, y, 'Y')
        c.stamp(px0 - 1, 13, ["..yGy", ".yGGGy", "yYYYYYy"][:2])
        c.stamp(px0 - 1, 15, ["yYYYYy"])
    for x in range(4, 20):
        t = (x - 11.5) / 8
        y = round(5 + 4 * (1 - t * t))
        c.set(x, y, 'S')
        c.set(x, y + 1, 'R')
        if x % 3 == 0:
            c.set(x, y, 'T')
    c.set(4, 5, 'G'); c.set(19, 5, 'G')
    return sprite(3, 2, c.rows())


def bull_statue():
    """A charging bull, in gold, on a black marble plinth."""
    c = Canvas(16, 16)
    c.stamp(0, 1, [
        "................",
        "..c.............",
        "..Hc....yGGy....",
        "...HGyyGHHHGGy.Y",
        "..yGGHGGGGGGGGyY",
        ".yGHGGGGGGGGGGGy",
        "yGGGGYGGGGGGGGy.",
        ".yyy.yGY..yGGY..",
        ".....GY.....GY..",
        "....yY.....yY...",
    ])
    c.stamp(1, 11, [
        "kkkkkkkkkkkkkk",
        "k333333333333k",
        "k2222GHGG2222k",
        "k111111111111k",
        "kkkkkkkkkkkkkk",
    ])
    return sprite(2, 2, c.rows())


def cocktail_table():
    return sprite(2, 2, [
        ".TTTTTTTTTTTTTT.",
        "yGGGGGGGGGGGGGGy",
        ".yYYYYYYYYYYYYy.",
        "......kGYk......",
        "......kGYk......",
        "......kGYk......",
        "......kGYk......",
        "......kGYk......",
        "......kGYk......",
        "......kGYk......",
        "......kGYk......",
        ".....yGHGYy.....",
        "....yGGGGGGy....",
        "...yGGGGGGGGy...",
        "...kYYYYYYYYk...",
        "....kkkkkkkk....",
    ])


def credenza():
    return sprite(3, 1, [
        "kHHHHHHHHHHHHHHHHHHHHHHk",
        "kYYYYYYYYYYYYYYYYYYYYYYk",
        "kNNNNNNNkNNNNNNNkNNNNNNk",
        "kBBBBBBBkBBBBBBBkBBBBBBk",
        "kBBBGBBBkBBBGBBBkBBBGBBk",
        "kBBBBBBBkBBBBBBBkBBBBBBk",
        "kbbbbbbbkbbbbbbbkbbbbbbk",
        ".yG..................Gy.",
    ])


def stock_ticker():
    c = Canvas(24, 8)
    for y in range(8):
        for x in range(24):
            edge = x in (0, 23) or y in (0, 7)
            c.set(x, y, 'G' if edge else 'v')
    for x in range(24):
        c.set(x, 0, 'H')
        c.set(x, 7, 'y')
    c.set(0, 0, 'y'); c.set(23, 0, 'y')
    c.stamp(2, 1, ["W.WW"])                                    # ticker text
    c.stamp(2, 2, ["V.VV"])
    pts = [6, 6, 5, 5, 4, 5, 4, 3, 4, 4, 3, 2, 3, 2, 2, 1, 2, 1, 1]
    for i, y in enumerate(pts):
        x = 3 + i
        c.set(x, y, 'I')
        for yy in range(y + 1, 7):
            c.set(x, yy, 'h' if yy > y + 1 else 'i')
    c.set(5, 5, 'S'); c.set(8, 4, 'S')                          # red ticks
    c.stamp(19, 1, ["J.", "JJ"])                                 # up arrow
    c.set(20, 3, 'J')
    return sprite(3, 1, c.rows())


# --- 1x1, sitting on the bottom of their cell ---------------------------------

SMALL = {
    'wine_glass': [
        "........",
        "..e...e.",
        "..eTSSe.",
        "...eSe..",
        "....e...",
        "....e...",
        "....e...",
        "...eee..",
    ],
    'champagne_flute': [
        "........",
        "...e.e..",
        "...eWe..",
        "...eHe..",
        "...eGe..",
        "....e...",
        "....e...",
        "...eee..",
    ],
    'clinking_glasses': [
        ".W....W.",
        "e.e..e.e",
        "eSe..eHe",
        ".eS..Ge.",
        "..e..e..",
        "..e..e..",
        "..e..e..",
        ".eee.eee",
    ],
    'wine_bottle': [
        "....S...",
        "....S...",
        "....h...",
        "...ihh..",
        "...ccc..",
        "...cSc..",
        "...ihh..",
        "...hhg..",
    ],
    'decanter': [
        "...eee..",
        "....e...",
        "....e...",
        "...eee..",
        "..eOOOe.",
        "..eOOYe.",
        "..eYYYe.",
        "...eee..",
    ],
    'ice_bucket': [
        ".....S..",
        ".....h..",
        "....hh..",
        "..zWhhz.",
        ".HHHHHHH",
        ".yGGGGGY",
        "..YGGGY.",
        "..yyyyy.",
    ],
    'gold_bars': [
        "........",
        "........",
        "....W...",
        "...HH...",
        "..yGGY..",
        ".HH..HH.",
        "yGGYyGGY",
        "yyyyyyyy",
    ],
    'money_bag': [
        "........",
        "..y.y...",
        "...y....",
        "..lGGm..",
        ".lGMMMm.",
        ".MMGMMm.",
        ".MMMGMm.",
        "..GGmm..",
    ],
    'bankers_lamp': [
        "........",
        ".hhhhh..",
        "hiIJIih.",
        "hhhhhhh.",
        ".c.G.c..",
        "...Y....",
        "...Y....",
        ".yGGGy..",
    ],
    'briefcase': [
        "........",
        "........",
        "...yy...",
        "..y..y..",
        "kNNNNNNk",
        "kNGNNGNk",
        "kBBBBBBk",
        "kkkkkkkk",
    ],
    'red_phone': [
        "........",
        "........",
        ".kkkkkk.",
        "kTSSSSTk",
        "kSk..kSk",
        ".kSGGSk.",
        "kSGkkGSk",
        "kkkkkkkk",
    ],
    'cash_stack': [
        "........",
        "........",
        "........",
        "..JIIII.",
        ".JIIIIi.",
        ".iiWWii.",
        ".IIWWII.",
        ".hhhhhh.",
    ],
    'trophy': [
        ".HHHHHH.",
        "GYGGGGYG",
        "G.YGGY.G",
        ".y.YY.y.",
        "...GY...",
        "...GY...",
        "..yGGy..",
        ".kYYYYk.",
    ],
    'cigar_box': [
        "........",
        "........",
        "........",
        "........",
        ".mlMmMl.",
        "kNNNNNNk",
        "kBGGBBBk",
        "kkkkkkkk",
    ],
}

# name: (function, atlas x, atlas y, w, h, hangs from the ceiling,
#        one-way ledge: (texture row of its top, first x, last x + 1) or None)
PROPS = {
    'chandelier':       (chandelier,        0, 0, 3, 2, True, None),
    'executive_desk':   (executive_desk,    3, 0, 4, 2, False, (6, 0, 32)),
    'executive_chair':  (executive_chair,   7, 0, 2, 2, False, None),
    'globe':            (globe,             9, 0, 2, 2, False, None),
    'bar_cart':         (bar_cart,         11, 0, 3, 2, False, (7, 2, 22)),
    'champagne_tower':  (champagne_tower,  14, 0, 2, 2, False, None),
    'grandfather_clock': (grandfather_clock, 0, 2, 1, 3, False, (2, 1, 7)),
    'bookshelf':        (bookshelf,         1, 2, 2, 3, False, (0, 0, 16)),
    'wine_rack':        (wine_rack,         3, 2, 2, 3, False, (0, 0, 16)),
    'topiary':          (topiary,           5, 2, 1, 3, False, None),
    'grand_piano':      (grand_piano,       6, 2, 4, 2, False, None),
    'sofa':             (sofa,             10, 2, 3, 2, False, (9, 1, 23)),
    'portrait':         (portrait,         13, 2, 2, 2, False, None),
    'credenza':         (credenza,          6, 4, 3, 1, False, (0, 0, 24)),
    'stock_ticker':     (stock_ticker,      9, 4, 3, 1, False, None),
    'cocktail_table':   (cocktail_table,    0, 5, 2, 2, False, (0, 0, 16)),
    'safe':             (safe,              2, 5, 2, 2, False, (1, 1, 15)),
    'velvet_rope':      (velvet_rope,       4, 5, 3, 2, False, None),
    'bull_statue':      (bull_statue,       7, 5, 2, 2, False, None),
}
for _i, _name in enumerate(SMALL):
    PROPS[_name] = (lambda n=_name: sprite(1, 1, SMALL[n]), 9 + _i % 7, 5 + _i // 7,
                    1, 1, False, None)
PROPS_COLS, PROPS_ROWS = 16, 7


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
        for y, row in enumerate(fn()):
            for x, ch in enumerate(row):
                c = rgba(ch)
                if c:
                    px[ax * T + x, ay * T + y] = c
    return img


def tres_props_block():
    """The [sub_resource] lines for office_penthouse_tileset.tres."""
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
# Preview: a mock room
# =============================================================================

def autotile_cell(solid, x, y):
    """Atlas coords for a solid foreground cell, like metal_autotile.gd."""
    def s(dx, dy):
        return solid(x + dx, y + dy)
    n, so, e, w = s(0, -1), s(0, 1), s(1, 0), s(-1, 0)
    if not w and not e:
        if not n and not so:
            return (5, 0), False
        if not n:
            return (5, 0), False
        if not so:
            return (5, 4), False
        return (5, 2), False
    if not n and not so:
        if not w:
            return (5, 0), True
        if not e:
            return (5, 4), True
        return (5, 2), True
    if not n:
        return ((0, 0) if not w else (4, 0) if not e else (2, 0)), False
    if not so:
        return ((0, 4) if not w else (4, 4) if not e else (2, 4)), False
    if not w:
        return (0, 2), False
    if not e:
        return (4, 2), False
    if not s(1, 1):
        return (6, 0), False
    if not s(-1, 1):
        return (7, 0), False
    if not s(1, -1):
        return (6, 1), False
    if not s(-1, -1):
        return (7, 1), False
    return (2, 2), False


def preview(fg, bg, props, path):
    """A made-up room showing every piece, scaled 4x."""
    random.seed(3)
    CW, CH = 48, 27
    room = [[False] * CW for _ in range(CH)]

    def fill(x0, y0, x1, y1):
        for y in range(y0, y1):
            for x in range(x0, x1):
                room[y][x] = True
    fill(0, 0, CW, 2)            # ceiling
    fill(0, 0, 2, CH)            # walls
    fill(CW - 2, 0, CW, CH)
    fill(0, CH - 3, CW, CH)      # floor
    fill(18, 15, 24, 17)         # floating block
    fill(38, 2, 40, 8)           # hanging block
    fill(25, 9, 26, 13)          # 1-thick pillar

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

    # Background wall
    for y in range(CH):
        for x in range(CW):
            v = 0 if random.random() < 0.7 else random.randint(1, 3)
            tile = (v, 0)
            if not solid(x, y) and solid(x, y - 1):
                tile = (0, 1)                # crown under a ceiling
            elif not solid(x, y) and solid(x, y + 1) and y == CH - 4:
                tile = (3, 1)                # baseboard
            blit(bg, *tile, x, y)
    for ty in range(5):                      # window
        for tx in range(5):
            blit(bg, 4 + tx, ty, 14 + tx, 5 + ty)
    for ty, row in enumerate((0, 1, 1, 2)):  # window with blinds
        for tx in range(3):
            blit(bg, 9 + tx, row, 30 + tx, 5 + ty)
    for tx, col in enumerate((4, 5, 8)):
        blit(bg, col, 4, 30 + tx, 9)
    for x in (4, 12, 22, 28, 35, 43):
        blit(bg, 3, 2, x, 7)                 # sconces
    blit(bg, 0, 3, 41, 10, 2, 1)             # pillar
    for y in range(11, 23):
        blit(bg, 0, 4, 41, y, 2, 1)
    blit(bg, 0, 5, 41, 23, 2, 1)
    blit(bg, 1, 2, 3, 23); blit(bg, 2, 2, 17, 21)
    # Foreground
    for y in range(CH):
        for x in range(CW):
            if room[y][x]:
                (ax, ay), tr = autotile_cell(solid, x, y)
                blit(fg, ax, ay, x, y, transpose=tr)
    for x, t in ((4, 4), (5, 5), (6, 5), (7, 6)):        # gold ledge
        blit(fg, t, 5, x, 17)
    for x, t in ((30, 4), (31, 5), (32, 6)):
        blit(fg, t, 5, x, 14)
    for y in range(8, 24):                               # champagne fall
        blit(fg, 0, 5, 36, y)
    for x in (14, 15, 16):
        blit(fg, 0, 6, x, 23)                            # spikes
    blit(fg, 6, 2, 44, 21); blit(fg, 6, 3, 44, 22); blit(fg, 6, 3, 44, 23)
    blit(fg, 6, 4, 24, 14)                               # breakable
    # Props (top-left cell of each)
    place = {
        'chandelier': [(8, 2), (26, 2)],
        'bookshelf': [(2, 21)], 'grandfather_clock': [(4, 21)],
        'executive_desk': [(5, 22)], 'executive_chair': [(9, 22)],
        'globe': [(11, 22)], 'topiary': [(13, 21)], 'portrait': [(6, 12)],
        'stock_ticker': [(9, 13)],
        'gold_bars': [(4, 16)], 'money_bag': [(5, 16)], 'cash_stack': [(6, 16)],
        'trophy': [(7, 16)],
        'champagne_tower': [(20, 13)], 'wine_glass': [(18, 14)],
        'champagne_flute': [(23, 14)],
        'velvet_rope': [(17, 22)],
        'sofa': [(20, 22)], 'cocktail_table': [(23, 22)],
        'clinking_glasses': [(23, 21)], 'ice_bucket': [(24, 21)],
        'grand_piano': [(25, 22)], 'bull_statue': [(29, 22)],
        'credenza': [(31, 23)], 'decanter': [(31, 22)], 'wine_bottle': [(32, 22)],
        'cigar_box': [(33, 22)], 'bankers_lamp': [(30, 13)], 'briefcase': [(31, 13)],
        'red_phone': [(32, 13)],
        'bar_cart': [(37, 22)], 'wine_rack': [(39, 21)], 'safe': [(42, 22)],
    }
    for name, spots in place.items():
        _, ax, ay, w, h, _, _ = PROPS[name]
        for cx, cy in spots:
            blit(props, ax, ay, cx, cy, w, h)
    big = img.resize((img.width * 3, img.height * 3), Image.NEAREST)
    big.save(path)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--preview', help='also render a mock room to this PNG')
    ap.add_argument('--out', default=OUT, help='folder to write the PNGs to')
    ap.add_argument('--tres', action='store_true',
                    help='print the props atlas tiles for the .tres')
    args = ap.parse_args()
    if args.tres:
        print(tres_props_block())
        return
    fg = build_foreground(os.path.join(OUT, 'lobby.png'))
    fg.save(os.path.join(args.out, 'penthouse.png'))
    props = build_props()
    props.save(os.path.join(args.out, 'penthouse_props.png'))
    print('wrote penthouse.png and penthouse_props.png to', args.out)
    if args.preview:
        bg = Image.open(os.path.join(args.out, 'penthouse_background.png')).convert('RGBA')
        preview(fg, bg, props, args.preview)
        print('preview ->', args.preview)


if __name__ == '__main__':
    main()
