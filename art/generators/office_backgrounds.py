"""Builds the office background tile atlases (one per foreground theme):
assets/tile sets/office/<theme>_background.png, source 1 ("Background") of
each office_<theme>_tileset.tres. Run: python3 office_backgrounds.py (needs Pillow);
add --only penthouse (comma-separated) to rebuild just those themes. (The
lobby atlas in assets/ was touched up after it was generated: rebuilding it
undoes that.)

Every theme uses the same layout, so a room keeps its look when you swap its
tileset for another office theme. 8x8 tiles, 12 x 6 of them (96 x 48 px):

      0        1        2        3       | 4    5    6    7    8   | 9     10    11
  r0  wall A   wall B   wall C   wall D  | TL   T    T|   T    TR  | blinds top (frame + rail)
  r1  crown    shadow   rail     base    | L    .    |    .    R   | blinds slats
  r2  vent     outlet   switch   sconce  | L-   -    +    -    -R  | blinds bottom bar
  r3  pillar   pillar   glass            | L    .    |    .    R   | blinds shut
  r4  pillar   pillar                    | BL   B    B|   B    BR  |
  r5  pillar   pillar                    |

  walls      A-D tile with each other in any order (paint at random)
  crown      top of a wall, right under a ceiling
  shadow     wall darkened under a ceiling
  rail       chair rail across the middle of a wall
  base       baseboard, right on top of a floor
  window     the 5x5 block is a whole window (stamp it), or use its pieces:
             corners, edges, | mullion, - transom, + crossing
  glass      a faint, even tint over the city (all the window's panes are it too)
  pillar     2 wide: capital, shaft (repeat it), base
  blinds     replace a window's rows with these: top (with the frame), slats
             (repeat), bottom bar, or shut slats; left/middle/right pieces

scripts/tiles/background_autotile.gd auto-tiles the walls, windows and blinds
by these coordinates: move a tile here and move it there too.
"""
import os
import sys
from PIL import Image

T = 8
COLS, ROWS = 12, 6

# --- Apollo palette (art/apollo.gpl) ---------------------------------------
C = {
    'ink0': (9, 10, 20), 'ink1': (16, 20, 31), 'ink2': (21, 29, 40),
    'sl0': (32, 46, 55), 'sl1': (57, 74, 80), 'sl2': (87, 114, 119), 'sl3': (129, 151, 150),
    'sl4': (168, 181, 178), 'sl5': (199, 207, 204), 'wht': (235, 237, 233),
    'nv0': (23, 32, 56), 'nv1': (37, 58, 94), 'nv2': (60, 94, 139), 'bl3': (79, 143, 186),
    'bl4': (115, 190, 211), 'bl5': (164, 221, 219),
    'g0': (25, 51, 45), 'g1': (37, 86, 46), 'g2': (70, 130, 50),
    'tn0': (77, 43, 50), 'tn1': (122, 72, 65), 'tn2': (173, 119, 87), 'tn3': (192, 148, 115),
    'tn4': (215, 181, 148), 'tn5': (231, 213, 179),
    'br0': (52, 28, 39), 'br1': (96, 44, 44), 'br2': (136, 75, 43), 'br3': (190, 119, 43),
    'br4': (222, 158, 65), 'br5': (232, 193, 112),
    'pl0': (36, 21, 39), 'pl1': (65, 29, 49), 'pl2': (117, 36, 56), 'pl3': (165, 48, 48),
    'pu0': (30, 29, 57), 'pu1': (64, 39, 81), 'pu2': (122, 54, 123),
}
# One step darker along each ramp (for shadows)
DARKER = {
    'wht': 'sl5', 'sl5': 'sl4', 'sl4': 'sl3', 'sl3': 'sl2', 'sl2': 'sl1', 'sl1': 'sl0', 'sl0': 'ink2',
    'ink2': 'ink1', 'ink1': 'ink0', 'ink0': 'ink0',
    'bl5': 'bl4', 'bl4': 'bl3', 'bl3': 'nv2', 'nv2': 'nv1', 'nv1': 'nv0', 'nv0': 'ink1',
    'g2': 'g1', 'g1': 'g0', 'g0': 'ink1',
    'tn5': 'tn4', 'tn4': 'tn3', 'tn3': 'tn2', 'tn2': 'tn1', 'tn1': 'tn0', 'tn0': 'br0',
    'br5': 'br4', 'br4': 'br3', 'br3': 'br2', 'br2': 'br1', 'br1': 'br0', 'br0': 'pl0',
    'pl3': 'pl2', 'pl2': 'pl1', 'pl1': 'pl0', 'pl0': 'ink0',
    'pu2': 'pu1', 'pu1': 'pu0', 'pu0': 'ink0',
}
CLEAR = None   # see-through pixel


# --- Themes ------------------------------------------------------------------
# wall: (dark, base, light) for the wall pattern; trim / frame: (dark, base, light)
# blind: (dark, light) slats
THEMES = {
    'lobby':      dict(pattern='stone',      wall=('ink1', 'ink2', 'sl0'), trim=('sl0', 'sl1', 'sl2'),
                       frame=('sl1', 'sl2', 'sl3'), blind=('sl2', 'sl3')),
    'boardroom':  dict(pattern='wood_v',     wall=('ink0', 'pl0', 'br0'), trim=('br0', 'br1', 'br2'),
                       frame=('br1', 'br2', 'tn2'), blind=('tn2', 'tn3')),
    'break_room': dict(pattern='tiles',      wall=('ink1', 'nv0', 'nv1'), trim=('sl0', 'sl1', 'sl2'),
                       frame=('sl1', 'sl2', 'sl3'), blind=('sl2', 'sl3')),
    'cubicles':   dict(pattern='fabric',     wall=('ink1', 'ink2', 'nv0'), trim=('tn0', 'tn1', 'tn2'),
                       frame=('tn0', 'tn1', 'tn2'), blind=('tn2', 'tn3')),
    'mail_room':  dict(pattern='planks_h',   wall=('pl0', 'br0', 'tn0'), trim=('tn0', 'tn1', 'tn2'),
                       frame=('tn0', 'tn1', 'tn2'), blind=('tn2', 'tn3')),
    'penthouse':  dict(pattern='carpet',     wall=('pl0', 'pl1', 'pl2'), trim=('br2', 'br3', 'br4'),
                       frame=('br2', 'br3', 'br4'), blind=('pl2', 'pl3'),
                       plate=('br2', 'br3', 'br4', 'br5'), crown_gap=False),
    'records':    dict(pattern='pinstripe',  wall=('ink2', 'g0', 'sl0'), trim=('br0', 'br1', 'br2'),
                       frame=('br1', 'br2', 'tn2'), blind=('tn2', 'tn3')),
    'security':   dict(pattern='cinder',     wall=('ink1', 'ink2', 'sl0'), trim=('ink2', 'sl0', 'sl1'),
                       frame=('sl0', 'sl1', 'sl2'), blind=('sl1', 'sl2')),
    'servers':    dict(pattern='metal',      wall=('ink0', 'ink1', 'ink2'), trim=('ink2', 'sl0', 'sl1'),
                       frame=('sl0', 'sl1', 'sl2'), blind=('sl1', 'sl2'), accent='bl3'),
    'storage':    dict(pattern='corrugated', wall=('ink1', 'ink2', 'sl0'), trim=('sl0', 'sl1', 'sl2'),
                       frame=('sl1', 'sl2', 'sl3'), blind=('sl2', 'sl3'), accent='br4'),
}


class Tile:
    """An 8x8 grid of palette names (or CLEAR / (name, alpha) for see-through)."""

    def __init__(self, fill=CLEAR):
        self.p = [[fill] * T for _ in range(T)]

    def set(self, x, y, c):
        if 0 <= x < T and 0 <= y < T:
            self.p[y][x] = c

    def get(self, x, y):
        return self.p[y][x]

    def copy(self):
        t = Tile()
        t.p = [row[:] for row in self.p]
        return t


def darker(c):
    if c is None or isinstance(c, tuple):
        return c
    return DARKER[c]


# --- Wall patterns -----------------------------------------------------------
# Each one tiles with itself in every direction (periods divide 8), so the
# four variants can be painted in any order.

def wall_tile(theme, variant):
    d, b, l = theme['wall']
    pat = theme['pattern']
    t = Tile(b)
    if pat == 'stone':
        # Stone cladding: a seam along the bottom; some variants end a slab
        # (vertical seam on the right), so random paint gives random lengths.
        for x in range(T):
            t.set(x, 7, d)
            t.set(x, 0, l if x % 7 else b)
        if variant in (1, 3):
            for y in range(T):
                t.set(7, y, d)
            t.set(0 if variant == 3 else 6, 1, l)
        if variant == 2:   # faint vein
            for i, (x, y) in enumerate([(1, 5), (2, 4), (3, 4), (4, 3), (5, 2)]):
                t.set(x, y, l)
        if variant == 3:
            t.set(2, 5, d)
    elif pat == 'wood_v':
        # Vertical planks 4 px wide, dark grooves, sparse grain
        for y in range(T):
            t.set(0, y, d)
            t.set(4, y, d)
            t.set(1, y, l)
            t.set(5, y, l)
        grain = {0: [(2, 2), (6, 5)], 1: [(3, 6), (6, 1), (7, 2)], 2: [(2, 5), (3, 1)], 3: [(6, 3), (2, 0)]}
        for x, y in grain[variant]:
            t.set(x, y, d)
        if variant == 2:   # knot
            t.set(6, 4, d)
            t.set(7, 4, l)
            t.set(6, 3, l)
    elif pat == 'tiles':
        # 4x4 ceramic tiles, dark grout, a lit corner on each
        for y in range(T):
            for x in range(T):
                if x % 4 == 3 or y % 4 == 3:
                    t.set(x, y, d)
        if variant == 1:   # a glint on one tile
            t.set(0, 0, l)
            t.set(1, 0, l)
            t.set(0, 1, l)
        if variant == 2:   # cracked tile
            for x, y in [(4, 0), (5, 1), (5, 2)]:
                t.set(x, y, d)
        if variant == 3:   # a glint on another
            t.set(4, 4, l)
            t.set(4, 5, l)
    elif pat == 'fabric':
        # Woven fabric: a faint diagonal weave
        for y in range(T):
            for x in range(T):
                if (x + y * 3) % 8 == 0:
                    t.set(x, y, l)
                elif (x * 3 + y) % 8 == 5:
                    t.set(x, y, d)
        if variant == 1:
            t.set(3, 3, l)
            t.set(4, 3, l)
        if variant == 2:   # pin hole
            t.set(5, 2, d)
        if variant == 3:
            for x in range(T):
                if x % 2 == 0:
                    t.set(x, 7, d)
    elif pat == 'planks_h':
        # Horizontal boards 4 px tall
        for x in range(T):
            t.set(x, 3, d)
            t.set(x, 7, d)
            t.set(x, 0, l)
            t.set(x, 4, l)
        if variant == 1:   # board ends on the top board
            for y in range(0, 3):
                t.set(5, y, d)
            t.set(6, 0, l)
        if variant == 2:   # board ends on the bottom board
            for y in range(4, 7):
                t.set(2, y, d)
            t.set(3, 4, l)
        if variant == 3:   # nail heads
            t.set(1, 1, d)
            t.set(6, 5, d)
    elif pat == 'damask':
        # Wallpaper: a small diamond in every tile, dots between
        for x, y in [(3, 1), (2, 2), (4, 2), (1, 3), (5, 3), (2, 4), (4, 4), (3, 5)]:
            t.set(x, y, l)
        t.set(3, 3, l if variant != 1 else b)
        t.set(7, 7, l)
        if variant == 2:
            t.set(3, 3, d)
        if variant == 3:   # gold fleck
            t.set(3, 3, 'br2')
    elif pat == 'carpet':
        # Red carpet: a quiet diamond lattice, a dark dot in each diamond.
        # Darker than the penthouse's foreground carpet, so blocks stand out.
        for y in range(T):
            for x in range(T):
                if (x + y) % 8 == 0 or (x - y) % 8 == 0:
                    t.set(x, y, d)
        t.set(4, 4, d)
        if variant == 1:   # no dot
            t.set(4, 4, b)
        if variant == 2:   # a faint red dot, now and then
            t.set(4, 4, l)
        if variant == 3:   # a stray dark speck
            t.set(2, 6, d)
    elif pat == 'pinstripe':
        # Old library wallpaper: thin stripes, some water stains
        for y in range(T):
            t.set(2, y, l)
        if variant == 1:
            for x, y in [(3, 5), (4, 5), (4, 6), (3, 6), (5, 6)]:
                t.set(x, y, d)
        if variant == 2:
            for y in range(0, 8, 2):
                t.set(2, y, b)
        if variant == 3:
            t.set(4, 2, l)
            t.set(0, 6, d)
    elif pat == 'cinder':
        # Cinder blocks 8x4, running bond, lit top edge
        for x in range(T):
            t.set(x, 3, d)
            t.set(x, 7, d)
            t.set(x, 0, l if x != 7 else d)
            t.set(x, 4, l if x != 3 else d)
        for y in range(0, 3):
            t.set(7, y, d)
        for y in range(4, 7):
            t.set(3, y, d)
        specks = {0: [(2, 1), (5, 5)], 1: [(4, 2), (1, 6), (6, 5)], 2: [(1, 1)], 3: [(5, 1), (6, 2), (5, 6)]}
        for x, y in specks[variant]:
            t.set(x, y, d)
        if variant == 2:   # crack
            for x, y in [(5, 4), (5, 5), (6, 6)]:
                t.set(x, y, d)
    elif pat == 'metal':
        # Dark metal panels: seam right and bottom, rivets
        for i in range(T):
            t.set(7, i, d)
            t.set(i, 7, d)
            t.set(i, 0, l)
            t.set(0, i, l)
        t.set(0, 0, l)
        t.set(1, 1, l)
        if variant == 1:   # vent slots
            for x in range(2, 6):
                t.set(x, 3, d)
                t.set(x, 5, d)
        if variant == 2:   # status light
            t.set(5, 5, theme.get('accent', l))
            t.set(4, 5, d)
        if variant == 3:   # rivets
            t.set(2, 5, d)
            t.set(5, 2, d)
    elif pat == 'corrugated':
        # Corrugated sheet: vertical ribs every 4 px
        for y in range(T):
            t.set(0, y, l)
            t.set(3, y, d)
            t.set(4, y, l)
            t.set(7, y, d)
        if variant == 1:   # rust
            t.set(1, 5, 'br0')
            t.set(2, 6, 'br0')
            t.set(1, 6, 'br1')
        if variant == 2:   # dent
            t.set(5, 3, d)
            t.set(6, 3, d)
            t.set(5, 2, l)
        if variant == 3:   # sheet seam
            for x in range(T):
                t.set(x, 7, d)
                t.set(x, 6, 'ink1' if x % 4 == 3 else d)
    return t


# --- Trim & decor ------------------------------------------------------------

def crown_tile(theme):
    """Top of a wall, right under a ceiling: a molding, then wall. Themes with
    crown_gap=False drop the dark line above the molding, so it sits right
    against the ceiling (the wall below keeps its place in the pattern)."""
    td, tb, tl = theme['trim']
    t = wall_tile(theme, 0)
    rows = (['ink1'] if theme.get('crown_gap', True) else []) + [tl, tb, td]
    for y, c in enumerate(rows):
        for x in range(T):
            t.set(x, y, c)
    dent = len(rows) - 1
    for x in range(T):   # dentils
        if x % 2 == 0:
            t.set(x, dent, tb)
        t.set(x, dent + 1, darker(t.get(x, dent + 1)))
    return t


def shadow_tile(theme):
    """Wall in the shade of the ceiling above it."""
    t = wall_tile(theme, 0)
    for x in range(T):
        t.set(x, 0, darker(darker(t.get(x, 0))))
        t.set(x, 1, darker(t.get(x, 1)))
        if x % 2 == 0:
            t.set(x, 2, darker(t.get(x, 2)))
    return t


def rail_tile(theme):
    """Chair rail across the middle of a wall."""
    td, tb, tl = theme['trim']
    t = wall_tile(theme, 0)
    for x in range(T):
        t.set(x, 3, tl)
        t.set(x, 4, tb)
        t.set(x, 5, darker(t.get(x, 5)))
    if theme['pattern'] == 'corrugated':   # hazard stripe instead of a rail
        acc = theme.get('accent', tl)
        for x in range(T):
            t.set(x, 2, 'ink1')
            t.set(x, 3, acc if (x // 2) % 2 == 0 else 'ink1')
            t.set(x, 4, acc if ((x + 1) // 2) % 2 == 0 else 'ink1')
            t.set(x, 5, 'ink1')
    return t


def base_tile(theme):
    """Baseboard: sits right on top of a floor."""
    td, tb, tl = theme['trim']
    t = wall_tile(theme, 0)
    for x in range(T):
        t.set(x, 3, darker(t.get(x, 3)))
        t.set(x, 4, 'ink1')
        t.set(x, 5, tl)
        t.set(x, 6, tb)
        t.set(x, 7, td)
    return t


def vent_tile(theme):
    td, tb, tl = theme['trim']
    t = wall_tile(theme, 0)
    for y in range(1, 7):
        for x in range(1, 7):
            if y in (1, 6) or x in (1, 6):
                t.set(x, y, 'ink1')
            elif y % 2 == 0:
                t.set(x, y, tb)
            else:
                t.set(x, y, 'ink0')
    for x in range(2, 6):
        t.set(x, 2, tl)
    return t


def plate_colors(theme):
    """(shade, base, light, shine) for switch & outlet plates."""
    return theme.get('plate', ('sl2', 'sl3', 'sl4', 'sl5'))


def outlet_tile(theme):
    p2, p3, p4, _ = plate_colors(theme)
    t = wall_tile(theme, 0)
    for y in range(3, 8):
        for x in range(2, 6):
            t.set(x, y, p3 if y > 3 else p4)
    t.set(2, 3, 'ink1'); t.set(5, 3, 'ink1')
    for y in (4, 6):
        t.set(3, y, 'ink1')
        t.set(4, y, 'ink1')
    for x in range(2, 6):
        t.set(x, 7, p2)
    return t


def switch_tile(theme):
    p2, p3, p4, p5 = plate_colors(theme)
    t = wall_tile(theme, 0)
    for y in range(1, 6):
        for x in range(2, 5):
            t.set(x, y, p3 if y > 1 else p4)
    t.set(3, 2, p5)
    t.set(3, 3, p2)
    for x in range(2, 5):
        t.set(x, 6, darker(t.get(x, 6)))
    return t


def sconce_tile(theme):
    """A wall lamp, lit."""
    td, tb, tl = theme['trim']
    t = wall_tile(theme, 0)
    glow = ('br5', 120)
    for x, y in [(1, 1), (6, 1), (1, 4), (6, 4), (2, 0), (5, 0), (0, 2), (7, 2), (0, 3), (7, 3)]:
        t.set(x, y, glow)
    for x in range(2, 6):
        t.set(x, 1, 'br4')
        t.set(x, 2, 'br5' if 2 < x < 5 else 'br4')
        t.set(x, 3, 'br4')
    t.set(3, 2, 'tn5'); t.set(4, 2, 'tn5')
    for x in range(2, 6):
        t.set(x, 4, td)
    t.set(3, 5, tb); t.set(4, 5, tb)
    t.set(3, 6, td); t.set(4, 6, td)
    return t


def pillar_tiles(theme):
    """2 wide x 3 tall: capital, shaft, base (left & right halves)."""
    td, tb, tl = theme['trim']
    W = 16

    def shaft_col(x):
        if x in (0, 15):
            return 'ink1'
        if x == 1:
            return tl
        if x in (5, 10):
            return td      # fluting
        if x in (6, 11):
            return tl
        if x == 14:
            return td
        return tb

    out = {}
    for part in ('cap', 'shaft', 'base'):
        img = [[shaft_col(x) for x in range(W)] for _ in range(T)]
        if part == 'cap':
            for x in range(W):
                img[0][x] = 'ink1'
                img[1][x] = tl
                img[2][x] = tb
                img[3][x] = td
                img[4][x] = 'ink1'
                img[5][x] = tl if 0 < x < 15 else 'ink1'
        if part == 'base':
            for x in range(W):
                img[3][x] = 'ink1'
                img[4][x] = tl if 0 < x < 15 else 'ink1'
                img[5][x] = tb if 0 < x < 15 else 'ink1'
                img[6][x] = td if 0 < x < 15 else 'ink1'
                img[7][x] = 'ink1'
        for half in (0, 1):
            t = Tile()
            for y in range(T):
                for x in range(T):
                    t.set(x, y, img[y][half * 8 + x])
            out[(part, half)] = t
    return out


# --- Windows -----------------------------------------------------------------

GLASS = ('bl4', 40)         # the glass: a faint, even tint over the city
RECESS = ('ink0', 120)      # the glass's shadowed edge, under the frame


def render_window(theme, wt, ht, mullions=(), transoms=()):
    """A whole window as a (wt*8) x (ht*8) grid. Mullions/transoms are tile
    columns/rows that get a bar through their middle."""
    fd, fb, fl = theme['frame']
    W, H = wt * T, ht * T
    g = [[GLASS] * W for _ in range(H)]
    mx = [c * T + 3 for c in mullions]
    ty = [r * T + 3 for r in transoms]
    # Recess shadow just inside the frame (top and left) and beside bars
    for y in range(H):
        for x in range(W):
            if y == 3 or x == 3:
                g[y][x] = RECESS
            if any(x == m + 2 for m in mx) or any(y == t_ + 2 for t_ in ty):
                g[y][x] = RECESS
    # Bars
    for m in mx:
        for y in range(H):
            g[y][m] = fl
            g[y][m + 1] = fb
    for t_ in ty:
        for x in range(W):
            g[t_][x] = fl
            g[t_ + 1][x] = fb
    for m in mx:
        for t_ in ty:
            g[t_][m] = fl
            g[t_][m + 1] = fl
            g[t_ + 1][m] = fb
            g[t_ + 1][m + 1] = fd
    # Frame: outline, then a 2 px band (lit top/left, shaded bottom/right),
    # the sill along the bottom a px thicker.
    for y in range(H):
        for x in range(W):
            edge = min(x, y, W - 1 - x)
            bottom = H - 1 - y
            if x == 0 or y == 0 or x == W - 1 or bottom == 0:
                g[y][x] = 'ink1'
            elif bottom <= 3 and 0 < x < W - 1:
                g[y][x] = [None, fd, fb, fl][bottom]
            elif edge == 1:
                if y == 1 or x == 1:
                    g[y][x] = fl
                else:
                    g[y][x] = fd
            elif edge == 2 and bottom > 3:
                g[y][x] = fb
    # Bars meet the frame cleanly
    for m in mx:
        g[1][m] = fl
        g[1][m + 1] = fl
        g[2][m] = fb
        g[2][m + 1] = fb
    for t_ in ty:
        g[t_][1] = fl
        g[t_][2] = fb
        g[t_ + 1][1] = fl
        g[t_ + 1][2] = fb
        g[t_][W - 2] = fd
        g[t_][W - 3] = fb
        g[t_ + 1][W - 2] = fd
        g[t_ + 1][W - 3] = fb
    return g


def add_blinds(theme, g, y0, y1, shut=False, bar=True):
    """Hangs blinds over a rendered window's glass: head rail at pixel row y0
    (right under the frame), slats down to y1, then the bottom bar."""
    bd, bl = theme['blind']
    fd, fb, fl = theme['frame']
    W = len(g[0])
    xs = range(3, W - 3)          # the glass, inside the frame
    for y in range(y0 + 3, y1):
        k = (y - y0 - 3) % 4      # period 4 divides 8, so slat tiles repeat
        for x in xs:
            if shut:
                g[y][x] = bl if k % 2 == 0 else bd
            elif k == 0:
                g[y][x] = bl
            elif k == 1:
                g[y][x] = bd
            elif k == 2:
                g[y][x] = ('ink0', 90)   # the slat's shadow on the glass
            else:
                g[y][x] = GLASS          # the gap you see the city through
    for x in xs:                  # head rail
        g[y0][x] = fd
        g[y0 + 1][x] = fb
        g[y0 + 2][x] = fd
    if bar:
        for x in xs:
            g[y1][x] = bl
            g[y1 + 1][x] = fd
            if y1 + 2 < len(g):
                g[y1 + 2][x] = RECESS if g[y1 + 2][x] == GLASS else g[y1 + 2][x]
        cx = W - 6                # pull cord
        for y in range(y1 + 2, min(y1 + 6, len(g))):
            g[y][cx] = bd
        if y1 + 6 < len(g):
            g[y1 + 6][cx] = bl
    return g


def cut(g, tx, ty):
    t = Tile()
    for y in range(T):
        for x in range(T):
            t.set(x, y, g[ty * T + y][tx * T + x])
    return t


def window_tiles(theme):
    out = {}
    g = render_window(theme, 5, 5, mullions=(2,), transoms=(2,))
    for ty in range(5):
        for tx in range(5):
            out[(tx, ty)] = cut(g, tx, ty)
    return out


def blinds_tiles(theme):
    """3 wide: [top with rail, slats, bottom bar, shut slats] x [L, M, R]."""
    out = {}
    # A 3x5 window, blinds from right under the frame down to row 2's bar
    g = render_window(theme, 3, 5)
    g = add_blinds(theme, g, 3, 2 * T + 3)
    for tx in range(3):
        out[(tx, 0)] = cut(g, tx, 0)   # frame + head rail + slats
        out[(tx, 1)] = cut(g, tx, 1)   # slats
        out[(tx, 2)] = cut(g, tx, 2)   # slats end, bottom bar, cord
    shut = render_window(theme, 3, 5)
    shut = add_blinds(theme, shut, 3, 4 * T, shut=True, bar=False)
    for tx in range(3):
        out[(tx, 3)] = cut(shut, tx, 2)
    return out


def glass_tile():
    return Tile(GLASS)


# --- Atlas ---------------------------------------------------------------------

def build(theme):
    atlas = {}
    for v in range(4):
        atlas[(v, 0)] = wall_tile(theme, v)
    atlas[(0, 1)] = crown_tile(theme)
    atlas[(1, 1)] = shadow_tile(theme)
    atlas[(2, 1)] = rail_tile(theme)
    atlas[(3, 1)] = base_tile(theme)
    atlas[(0, 2)] = vent_tile(theme)
    atlas[(1, 2)] = outlet_tile(theme)
    atlas[(2, 2)] = switch_tile(theme)
    atlas[(3, 2)] = sconce_tile(theme)
    p = pillar_tiles(theme)
    for row, part in enumerate(('cap', 'shaft', 'base')):
        for half in (0, 1):
            atlas[(half, 3 + row)] = p[(part, half)]
    atlas[(2, 3)] = glass_tile()
    for (tx, ty), t in window_tiles(theme).items():
        atlas[(4 + tx, ty)] = t
    for (tx, ty), t in blinds_tiles(theme).items():
        atlas[(9 + tx, ty)] = t
    return atlas


def to_image(atlas):
    img = Image.new('RGBA', (COLS * T, ROWS * T), (0, 0, 0, 0))
    px = img.load()
    for (tx, ty), t in atlas.items():
        for y in range(T):
            for x in range(T):
                c = t.get(x, y)
                if c is None:
                    continue
                if isinstance(c, tuple):
                    name, a = c
                    px[tx * T + x, ty * T + y] = C[name] + (a,)
                else:
                    px[tx * T + x, ty * T + y] = C[c] + (255,)
    return img


def tile_list(atlas):
    """The tiles to register in the .tres (every one we drew), row by row."""
    return sorted(atlas, key=lambda k: (k[1], k[0]))


def main(out_dir, names=None):
    names = names or list(THEMES)
    for name in names:
        to_image(build(THEMES[name])).save(os.path.join(out_dir, f'{name}_background.png'))
    print('wrote', len(names), 'atlases to', out_dir)


if __name__ == '__main__':
    # python3 office_backgrounds.py [--only penthouse,lobby] [out_dir]
    here = os.path.dirname(os.path.abspath(__file__))
    args = sys.argv[1:]
    only = None
    if args and args[0] == '--only':
        only = args[1].split(',')
        args = args[2:]
    main(args[0] if args else os.path.join(here, '..', '..', 'assets', 'tile sets', 'office'), only)
