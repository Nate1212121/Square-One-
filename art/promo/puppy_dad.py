"""Promo picture: Dad making puppy eyes, for the "please rate our game" post.

Dad is redrawn front-on at 40 x 40 (the in-game sprite is 12 x 12, facing
sideways) in the sprite's own greens, with big glossy pleading eyes, worried
brows, a wobbly mouth and one tear, cuddling his two kids (16 x 16, redrawn
from the 5 x 5 kid sprite) to his cheeks while they glare and grit their teeth
under anger marks. Under the moon, in front of the title screen's night
skyline (assets/sprites/story/title_city.png).

Run: python3 puppy_dad.py (needs Pillow). Writes next to this file:
  puppy_dad_post.png         1080 x 1080, Dad over the skyline
  puppy_dad_transparent.png  Dad alone on transparency, 12x pixels
"""
import os

from PIL import Image, ImageEnhance

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))

# --- the sprite's own greens (assets/sprites/characters/dad.png) ---
RIM_L = (157, 216, 145)   # A  lit rim, top-left
BODY = (141, 207, 127)    # B
SHINE = (226, 248, 218)   # C  specular / eye sparkle
EDGE = (120, 194, 107)    # D  shaded right edge + bottom
PANEL_L = (111, 182, 99)  # E  face panel's lit border
SOFT = (205, 238, 195)    # F  eye highlight
EYE = (65, 127, 55)       # G
FACE = (95, 170, 84)      # H
EYE_D = (58, 117, 49)     # I  brows, mouth
PANEL_D = (81, 158, 71)   # J  face panel's shaded border
BASE = (105, 173, 93)     # K
# extra darks so the eyes read as big and glossy
PUPIL = (24, 44, 28)
PUPIL_2 = (36, 70, 34)
# the tear (screens in square_one.gpl) and blush (hr)
TEAR = (111, 211, 255)
TEAR_D = (43, 127, 179)
TEAR_L = (226, 246, 255)
BLUSH = (214, 128, 140)
GOLD_L = (255, 241, 168)   # sparkles (gold_l in square_one.gpl)

W = H = 40

EYE_ART = [   # 8 x 10; '.' lets the face show through
    "..0000..",
    ".000000.",
    "0ww00000",
    "0www0000",
    "0ww00000",
    "00000000",
    "11111w11",
    "1111ww11",
    ".2ff222.",
    "..2222..",
]
EYE_KEY = {"0": PUPIL, "1": PUPIL_2, "2": EYE, "w": SHINE, "f": SOFT}

MOUTH_ART = [  # a little trembling frown
    "..xx..xx..",
    ".x..xx..x.",
]

TEAR_ART = [
    ".t.",
    "tTt",
    "TLT",
    "TTT",
    ".d.",
]
TEAR_KEY = {"t": TEAR_D, "T": TEAR, "L": TEAR_L, "d": TEAR_D}

# --- the kids (assets/sprites/characters/kid.png, 5 x 5) redrawn at 16 x 16 ---
# Their faces fill x 2..13, y 2..12. 'b' brow, 'e' eye, 'm' mouth, 'w' teeth.
KID_GRUMPY = [   # the left kid: a flat glare and a scowl
    "............",
    ".b........b.",
    ".bbb....bbb.",
    "..eee..eee..",
    "..eee..eee..",
    "............",
    "............",
    "....mmmm....",
    "...m....m...",
    "............",
    "............",
]
KID_GRIT = [     # the right kid: squished eye shut on Dad's side, teeth gritted
    "............",
    ".b........b.",
    ".bbb....bbb.",
    ".e.....eee..",
    "..eee..eee..",
    ".e..........",
    "............",
    "..mmmmmmmm..",
    "..mwmwwmwm..",
    "..mmmmmmmm..",
    "............",
]
KID_KEY = {"b": PUPIL_2, "e": PUPIL, "m": PUPIL_2, "w": SHINE}

RED = (232, 66, 63)      # red in square_one.gpl
ANGER_ART = [            # the cross-popping vein mark over an angry head
    ".r.r.",
    "rr.rr",
    ".....",
    "rr.rr",
    ".r.r.",
]


def stamp(px, art, key, ox, oy, flip=False):
    for y, row in enumerate(art):
        if flip:
            row = row[::-1]
        for x, ch in enumerate(row):
            if ch in key:
                px[(ox + x, oy + y)] = key[ch]


def dad():
    """Returns {(x, y): rgb} for the 40 x 40 front-facing Dad."""
    px = {}
    # body silhouette, corners rounded like the sprite's
    for y in range(34):
        skip = 2 if y == 0 else 1 if y == 1 else 0
        for x in range(skip, W - skip):
            if y <= 2:
                c = RIM_L if x < 20 else BODY
            elif x <= 2:
                c = RIM_L if y < 18 else BODY
            elif x >= 37:
                c = EDGE
            else:
                c = BODY
            px[(x, y)] = c
    # bottom thickness and the base under it
    for y in range(34, 37):
        for x in range(W):
            px[(x, y)] = BASE if x >= 38 else EDGE
    for y in range(37, 40):
        inset = 3 if y < 39 else 4
        for x in range(inset, W - inset):
            px[(x, y)] = BASE
    # specular L, top-left
    for x in range(3, 9):
        for y in range(3, 5):
            px[(x, y)] = SHINE
    for y in range(3, 9):
        for x in range(3, 5):
            px[(x, y)] = SHINE
    # the inset face panel, centred now that he faces us
    for y in range(6, 34):
        for x in range(6, 34):
            c = FACE
            if y <= 7:
                c = PANEL_L
            elif x <= 7 and y < 28:
                c = PANEL_L
            if y >= 32 or (x >= 32 and y >= 15):
                c = PANEL_D
            px[(x, y)] = c

    # worried brows: the inner ends lifted
    for (x, y) in [(10, 11), (11, 11), (12, 10), (13, 10), (14, 9), (15, 9)]:
        px[(x, y)] = EYE_D
        px[(39 - x, y)] = EYE_D
    # big glossy eyes (the sparkles sit top-left in both, like the sprite)
    stamp(px, EYE_ART, EYE_KEY, 10, 13)
    stamp(px, EYE_ART, EYE_KEY, 22, 13)
    # blush
    for x in range(9, 13):
        px[(x, 24)] = BLUSH
    for x in range(27, 31):
        px[(x, 24)] = BLUSH
    # wobbly mouth
    stamp(px, MOUTH_ART, {"x": EYE_D}, 15, 26)
    # one tear welling out of the right eye
    stamp(px, TEAR_ART, TEAR_KEY, 28, 21)
    return px


def kid(face):
    """Returns {(x, y): rgb} for a 16 x 16 kid, lit from the top-left like Dad."""
    px = {}
    for y in range(13):
        skip = 2 if y == 0 else 1 if y == 1 else 0
        for x in range(skip, 16 - skip):
            if y <= 1:
                c = RIM_L if x < 10 else BODY
            elif x <= 1:
                c = RIM_L if y < 7 else BODY
            elif x >= 14:
                c = EDGE
            else:
                c = FACE
            px[(x, y)] = c
    for y, inset in ((13, 1), (14, 1), (15, 2)):
        for x in range(inset, 16 - inset):
            px[(x, y)] = BASE
    for (x, y) in ((2, 2), (3, 2), (2, 3)):
        px[(x, y)] = SHINE
    stamp(px, face, KID_KEY, 2, 2)
    return px


def group():
    """Dad with a kid squished against each cheek, plus their anger marks.
    Coordinates are Dad's: the kids hang 7 pixels out past each side."""
    px = dad()
    for face, ox, oy in ((KID_GRUMPY, -7, 21), (KID_GRIT, 31, 21)):
        k = {(x + ox, y + oy): c for (x, y), c in kid(face).items()}
        # a contact shadow on Dad all round each kid, deeper down-right
        # (away from the light), so the same greens don't run together
        shade = {}
        for (x, y) in k:
            for ddx in (-1, 0, 1):
                for ddy in (-1, 0, 1):
                    p = (x + ddx, y + ddy)
                    if p in px and p not in k:
                        shade[p] = min(shade.get(p, 1.0), 0.72)
            for p in ((x + 1, y + 1), (x + 2, y + 1), (x + 1, y + 2)):
                if p in px and p not in k:
                    shade[p] = min(shade.get(p, 1.0), 0.72 if p in shade else 0.84)
        for p, f in shade.items():
            r, g, b = px[p]
            px[p] = (int(r * f), int(g * f), int(b * f))
        px.update(k)
    stamp(px, ANGER_ART, {"r": RED}, -11, 16)
    stamp(px, ANGER_ART, {"r": RED}, 46, 16)
    return px


def render(px, scale):
    """Renders px at scale; returns (image, (x, y) of px's origin in it)."""
    x0 = min(x for x, _ in px)
    y0 = min(y for _, y in px)
    x1 = max(x for x, _ in px)
    y1 = max(y for _, y in px)
    im = Image.new("RGBA", ((x1 - x0 + 1) * scale, (y1 - y0 + 1) * scale), (0, 0, 0, 0))
    for (x, y), c in px.items():
        x, y = x - x0, y - y0
        im.paste(c + (255,), (x * scale, y * scale, (x + 1) * scale, (y + 1) * scale))
    return im, (-x0 * scale, -y0 * scale)


def sparkle(im, cx, cy, s, color, arm=2):
    """A crisp 4-point star like the skyline's, in s-sized pixels."""
    cells = [(0, 0)] + [(d * i, 0) for d in (-1, 1) for i in range(1, arm + 1)] \
        + [(0, d * i) for d in (-1, 1) for i in range(1, arm + 1)]
    for dx, dy in cells:
        x, y = cx + dx * s, cy + dy * s
        im.paste(color + (255,), (x, y, x + s, y + s))


def main():
    S = 12   # screen pixels per Dad pixel
    BG = 6   # screen pixels per skyline pixel (exactly half Dad's)

    city = Image.open(os.path.join(ROOT, "assets/sprites/story/title_city.png")).convert("RGBA")
    crop = city.crop((210, 0, 390, 180))      # 180 x 180: the moon over the right-hand towers
    bg = crop.resize((180 * BG, 180 * BG), Image.NEAREST)
    # dim the skyline so Dad pops, but leave the moon bright behind him
    dim = ImageEnhance.Brightness(bg).enhance(0.55)
    moon = Image.new("L", crop.size, 0)
    for y in range(45):
        for x in range(crop.width):
            if crop.getpixel((x, y))[0] > 150:
                moon.putpixel((x, y), 255)
    bg = Image.composite(bg, dim, moon.resize(bg.size, Image.NEAREST))

    art, (ox, oy) = render(group(), S)
    post = bg.copy()
    dx = (1080 - W * S) // 2    # Dad's own top-left, centred
    dy = 276
    post.alpha_composite(art, (dx - ox, dy - oy))

    # a few sparkles around his head (Dad pixels -> screen)
    for (cx, cy, col) in [(-6, 5, GOLD_L), (44, 2, SHINE), (-3, -4, SHINE), (48, 9, GOLD_L)]:
        sparkle(post, dx + cx * S, dy + cy * S, 12, col)

    post.convert("RGB").save(os.path.join(HERE, "puppy_dad_post.png"))
    art.save(os.path.join(HERE, "puppy_dad_transparent.png"))
    print("wrote puppy_dad_post.png and puppy_dad_transparent.png")


if __name__ == "__main__":
    main()
