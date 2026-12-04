"""UI skin pieces: wooden plaques, washi paper card, hanko stamp, hanging turn sign."""
import random
from pxlib import *

DISABLED = [hx(h) for h in ('#6b5a4c', '#7d6b5b', '#8f7c6a', '#a08c78', '#b3a08a')]


def _round(im, w, h):
    for (x, y) in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)):
        im.set(x, y, CLEAR)


def plaque(w=96, h=24, state='normal'):
    tones = {'normal': WOOD[4:9], 'hover': WOOD[5:9] + [IVORY], 'pressed': WOOD[2:7], 'disabled': DISABLED}[state]
    im = Img(w, h)
    planks(im, 0, 0, w - 1, h - 1, h, False, tones, 7, seam=False, knots=False)
    hi, lo = (tones[-1], tones[0])
    im.hline(1, w - 2, 1, hi)
    im.vline(1, 1, h - 2, hi)
    im.hline(1, w - 2, h - 2, lo)
    im.vline(w - 2, 1, h - 2, lo)
    im.hline(2, w - 3, h - 3, tones[1])
    nail = BRASS[3] if state != 'disabled' else DISABLED[3]
    for (x, y) in ((4, 4), (w - 6, 4), (4, h - 6), (w - 6, h - 6)):
        im.rect(x, y, x + 1, y + 1, nail)
        im.set(x, y, BRASS[4] if state != 'disabled' else DISABLED[4])
    if state == 'hover':
        for x in range(3, w - 3):
            im.set(x, h - 4, GOLD[3])
    for x in range(w):
        im.set(x, 0, OUT); im.set(x, h - 1, OUT)
    for y in range(h):
        im.set(0, y, OUT); im.set(w - 1, y, OUT)
    _round(im, w, h)
    return im


def paper(w=96, h=64):
    rnd = random.Random(5)
    im = Img(w, h)
    im.rect(0, 0, w - 1, h - 1, CREAM[3])
    for _ in range(w * h // 18):
        im.set(rnd.randrange(w), rnd.randrange(h), CREAM[2] if rnd.random() < 0.7 else CREAM[4])
    im.hline(2, w - 3, 3, INDIGO[2]); im.hline(2, w - 3, h - 4, INDIGO[2])
    im.vline(2, 3, h - 4, INDIGO[2]); im.vline(w - 3, 3, h - 4, INDIGO[2])
    for (x, y) in ((2, 3), (w - 3, 3), (2, h - 4), (w - 3, h - 4)):
        im.rect(x - 1, y - 1, x + 1, y + 1, INDIGO[3])
    im.hline(1, w - 2, h - 2, CREAM[1]); im.vline(w - 2, 1, h - 2, CREAM[1])
    for x in range(w):
        im.set(x, 0, OUT); im.set(x, h - 1, OUT)
    for y in range(h):
        im.set(0, y, OUT); im.set(w - 1, y, OUT)
    _round(im, w, h)
    return im


def stamp(s=24):
    rnd = random.Random(9)
    im = Img(s, s)
    im.rect(1, 1, s - 2, s - 2, RED[3])
    for k in range(s):
        for p in ((k, 0), (k, s - 1), (0, k), (s - 1, k)):
            im.set(*p, CLEAR)
    for (x, y) in ((1, 1), (s - 2, 1), (1, s - 2), (s - 2, s - 2)):
        im.set(x, y, CLEAR)
    im.hline(2, s - 3, 2, RED[2]); im.hline(2, s - 3, s - 3, RED[1])
    im.vline(2, 2, s - 3, RED[2]); im.vline(s - 3, 2, s - 3, RED[1])
    cx = cy = (s - 1) / 2.0
    for y in range(s):
        for x in range(s):
            d = ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5
            if 4.6 <= d <= 7.4:
                im.set(x, y, CREAM[3])
    for _ in range(14):
        x, y = rnd.randrange(2, s - 2), rnd.randrange(2, s - 2)
        if im.get(x, y) == RED[3]:
            im.set(x, y, RED[4])
    return im


def sign(w=72, h=44):
    im = Img(w, h)
    for x in (14, w - 15):
        im.vline(x, 0, 14, CREAM[1]); im.vline(x + 1, 0, 14, WOOD[6])
    plank = plaque(w, 30, 'normal')
    im.blit(plank, 0, 12, blend=False)
    im.rect(w // 2 - 14, 16, w // 2 + 13, 33, CREAM[3])
    im.hline(w // 2 - 14, w // 2 + 13, 16, OUT); im.hline(w // 2 - 14, w // 2 + 13, 33, OUT)
    im.vline(w // 2 - 14, 16, 33, OUT); im.vline(w // 2 + 13, 16, 33, OUT)
    for y in range(17, 33):
        for x in range(w // 2 - 13, w // 2 + 13):
            if (x + y) % 5 == 0:
                im.set(x, y, CREAM[2])
    return im


def sheet():
    """Everything on one PNG, with a layout dict for the canvas."""
    items = [('plaque_normal', plaque(96, 24, 'normal')), ('plaque_hover', plaque(96, 24, 'hover')),
             ('plaque_pressed', plaque(96, 24, 'pressed')), ('plaque_disabled', plaque(96, 24, 'disabled')),
             ('paper', paper()), ('stamp', stamp()), ('sign', sign())]
    W = 104
    H = sum(i.h + 8 for _, i in items) + 4
    out = Img(W, H)
    layout, y = {}, 4
    for name, i in items:
        out.blit(i, 4, y, blend=False)
        layout[name] = {'x': 4, 'y': y, 'w': i.w, 'h': i.h}
        y += i.h + 8
    return out, layout
