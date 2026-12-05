"""Builds the dusk sky and skyline behind the Council tower in the intro
(scenes/story/intro.tscn) and the alarm cutaway (scripts/story/alarm_cutaway.gd)
into assets/sprites/story/, in the same style as the city outside the office
windows (city.py, whose buildings and sky strokes this reuses).
Run: python3 intro_skyline.py (needs Pillow). Every color is from art/apollo.gpl.

  night_sky.png     416 x 592, hangs at (-8, -56) behind everything: the camera
                    pans from the deep blue over the roof down to the afterglow
                    behind the street (y 470)
  skyline_far.png   400 x 150 at y 320: hazy far towers, the middle distance
                    and the one tower still catching the sun
  skyline_near.png  400 x 90 at y 380: the blocks across the street

The Council tower covers x 112..288, so only the two sides are drawn.
"""
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from city import Canvas, FAR_L, MID_L, NEAR_L, cloud, paint, streaks  # noqa: E402

SKY_X, SKY_Y = -8, -56   # where night_sky.png hangs in the world


def sky(out):
    W, H = 416, 592
    cv = Canvas(W, H)
    rng = random.Random(9)

    def row(y):   # world y -> texture row
        return y - SKY_Y

    # Bands by world y: deep blue over the roof, the glow behind the street
    bands = [(-56, 'nv0'), (64, 'nv1'), (186, 'sl1'), (272, 'sl2'), (330, 'sl3'), (384, 'lime'), (440, 'br5')]
    seams = {64: 14, 186: 14, 272: 12, 330: 10, 384: 16, 440: 10}
    for i, (y0, c) in enumerate(bands):
        y1 = bands[i + 1][0] if i + 1 < len(bands) else 470
        cv.rect(0, row(y0), W, y1 - y0, c)
    for i in range(1, len(bands)):
        y, c = bands[i]
        h = seams[y]
        streaks(cv, rng, row(y) - h, row(y) + h // 2, bands[i - 1][1], c)
    cv.rect(0, row(470), W, H - row(470), 'ink1')   # under the street (never seen)
    # Clouds, mostly out on the sides of the tower
    for x, y, n, c, under in [(262, 22, 110, 'nv1', None), (14, 112, 150, 'sl1', None),
                              (236, 150, 150, 'sl1', None), (96, 224, 180, 'sl2', None),
                              (4, 300, 120, 'sl1', 'sl3'), (262, 312, 140, 'sl1', 'tn4'),
                              (116, 364, 150, 'sl2', 'tn5')]:
        cloud(cv, rng, x, row(y), n, c, under)
    # Early stars, high up only
    for x, y, c in [(30, -34, 'sl3'), (74, -6, 'sl4'), (22, 30, 'sl2'), (96, 48, 'sl3'),
                    (318, -40, 'sl3'), (356, -12, 'sl2'), (392, 22, 'sl3'), (330, 54, 'sl2')]:
        cv.set(x - SKY_X, row(y), c, wrap=False)
    for x, y in [(60, -20), (372, 4)]:   # two brighter ones
        cv.set(x - SKY_X, row(y), 'sl4', wrap=False)
        for dx, dy in [(-1, 0), (1, 0), (0, -1), (0, 1)]:
            cv.set(x - SKY_X + dx, row(y) + dy, 'sl2', wrap=False)
    cv.save(os.path.join(out, 'night_sky.png'))


# skyline_far.png: two depths, the far towers behind the middle distance
FAR = [
    # left of the Council tower
    dict(x=0, w=14, top=58), dict(x=12, w=9, top=30, roof='spire', spire=12, face=2),
    dict(x=24, w=20, top=50, roof='step', steps=[(3, 7)]),
    dict(x=48, w=12, top=18, roof='crown'),
    dict(x=62, w=22, top=60), dict(x=84, w=10, top=36, mast=10, crossbar=True), dict(x=96, w=18, top=52),
    # right of it
    dict(x=288, w=16, top=54), dict(x=304, w=10, top=26, roof='spire', spire=14, face=2),
    dict(x=318, w=16, top=48, roof='dome'),
    dict(x=366, w=12, top=22, roof='crown'), dict(x=380, w=20, top=56),
]
MID = [
    dict(x=0, w=26, top=84, win='tall', lights=2),
    dict(x=28, w=16, top=70, roof='step', steps=[(3, 6)], win='dots', lights=1),
    dict(x=46, w=30, top=96, win='pair', lights=2),
    dict(x=78, w=20, top=64, roof='slant', rise=7, win='tall', lights=2),
    dict(x=100, w=14, top=88, win='dots', lights=1),
    dict(x=288, w=22, top=80, win='tall', lights=2),
    dict(x=312, w=22, top=94, win='pair', lights=2),
    dict(x=336, w=26, side=9, top=32, sunlit=True, stop=20),
    dict(x=364, w=18, top=72, roof='step', steps=[(3, 6)], win='dots', lights=1),
    dict(x=382, w=18, top=90, win='wide', lights=2),
]
NEAR = [
    dict(x=0, w=30, top=36, roof='water', tank_at=8, win='wide', lights=2, face=3),
    dict(x=32, w=36, top=52, win='big', lights=1, boxes=[(6, 6, 4)]),
    dict(x=70, w=44, top=24, win='tallbig', lights=2, rail=True),
    dict(x=286, w=42, top=42, win='big', lights=2, sign=(8, 26)),
    dict(x=330, w=28, top=58, roof='water', tank_at=12, win='wide', lights=1),
    dict(x=358, w=42, top=30, roof='step', steps=[(4, 6)], win='tallbig', lights=2),
]


def main(out):
    os.makedirs(out, exist_ok=True)
    sky(out)
    far = Canvas(400, 150)
    paint(far, dict(FAR_L, base=66), FAR, 31)
    paint(far, dict(MID_L, base=102, stop=20), MID, 37)
    far.save(os.path.join(out, 'skyline_far.png'))
    near = Canvas(400, 90)
    paint(near, dict(NEAR_L, base=64, stop=4), NEAR, 41)
    near.save(os.path.join(out, 'skyline_near.png'))
    print('ok')


if __name__ == '__main__':
    here = os.path.dirname(os.path.abspath(__file__))
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, '..', '..', 'assets', 'sprites', 'story'))
