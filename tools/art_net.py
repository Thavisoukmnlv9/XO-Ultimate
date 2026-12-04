"""LAN multiplayer art: 8 player avatars (32x32) and network icons (16x16).

Same rules as the rest of the game: palette ramps from pxlib, banded shading, 1px dark-chocolate
outline, no anti-aliasing. Avatars are tea-house folk: Daruma, Mochi, Tanuki, Kitsune, Maneki-neko,
Kappa, Tengu and a Sakura spirit.
"""
import math
from pxlib import *
import sprites as sp

S = 32


def _face(im, cx, eye_y, gap=7, kind='open', tall=False, blush=True, blush_y=None):
    ex = int(cx - gap / 2 - (1 if tall else 2))
    sp.eyes(im, kind, ex, eye_y, tall=tall)
    sp.eyes(im, kind, int(cx + gap / 2 - (1 if tall else 2)), eye_y, tall=tall)
    if blush:
        by = blush_y if blush_y is not None else eye_y + (4 if tall else 4)
        im.hline(int(cx - gap / 2 - 5), int(cx - gap / 2 - 3), by, BLUSH)
        im.hline(int(cx + gap / 2 + 2), int(cx + gap / 2 + 4), by, BLUSH)


def _smile(im, x, y, col=OUT):
    im.set(x - 1, y, col); im.set(x + 1, y, col); im.set(x, y + 1, col)


def _ear(im, pts, ramp, inner=None, inner_pts=None):
    fill_poly(im, pts, ramp[len(ramp) // 2])
    xs = [p[0] for p in pts]
    for y in range(S):
        for x in range(int(min(xs)) - 1, int(max(xs)) + 2):
            if im.get(x, y) == ramp[len(ramp) // 2] and not im.solid(x - 1, y):
                im.set(x, y, ramp[-2])
    if inner and inner_pts:
        fill_poly(im, inner_pts, inner)


def tanuki(eye='open', mouth='smile', raw=False):
    im = Img(S, S)
    brown = WOOD[2:8]
    _ear(im, [(6, 12), (8, 4), (13, 9)], brown, WOOD[1], [(8, 10), (9, 7), (11, 9.5)])
    _ear(im, [(26, 12), (24, 4), (19, 9)], brown, WOOD[1], [(24, 10), (23, 7), (21, 9.5)])
    shade_ellipse(im, 16, 18, 12, 11, brown)
    # pale muzzle + cheeks
    shade_ellipse(im, 16, 22, 7, 5.5, CREAM[1:], rim=False)
    # dark eye mask
    for cx in (11, 21):
        shade_ellipse(im, cx, 16, 4.2, 3.2, [WOOD[0], WOOD[1]], rim=False)
    sp.eyes(im, eye, 9, 14)
    sp.eyes(im, eye, 19, 14)
    im.rect(15, 20, 17, 21, OUT)          # nose
    im.set(16, 22, OUT)
    im.set(15, 23, OUT); im.set(17, 23, OUT)
    if mouth == 'open':
        im.rect(14, 24, 18, 26, OUT)
        im.hline(15, 17, 26, RED[3])
    im.hline(5, 7, 21, BLUSH); im.hline(25, 27, 21, BLUSH)
    return im if raw else outline(im)


def kitsune(eye='open', mouth='smile', raw=False):
    im = Img(S, S)
    white = CREAM[1:] + [IVORY]
    _ear(im, [(5, 14), (7, 2), (14, 10)], white, RED[3], [(7.5, 10), (8, 5), (11.5, 9)])
    _ear(im, [(27, 14), (25, 2), (18, 10)], white, RED[3], [(24.5, 10), (24, 5), (20.5, 9)])
    shade_ellipse(im, 16, 17, 11.5, 9.5, white)
    # pointed snout
    fill_poly(im, [(10, 20), (22, 20), (16, 29)], CREAM[3])
    for y in range(20, 30):
        for x in range(10, 23):
            if im.get(x, y) == CREAM[3] and not im.solid(x + 1, y):
                im.set(x, y, CREAM[1])
    im.rect(15, 27, 17, 28, OUT)
    # red mask markings
    for (x, y) in ((8, 12), (9, 11), (10, 11), (22, 11), (23, 11), (24, 12), (15, 8), (16, 8), (16, 7), (17, 8)):
        im.set(x, y, RED[3])
    if eye == 'open':       # sly narrowed eyes (its natural look)
        im.line(9, 15, 13, 14, OUT); im.line(19, 14, 23, 15, OUT)
    elif eye == 'closed':
        im.hline(9, 13, 15, OUT); im.hline(19, 23, 15, OUT)
    elif eye == 'happy':    # ^ ^
        im.line(9, 16, 11, 14, OUT); im.line(11, 14, 13, 16, OUT)
        im.line(19, 16, 21, 14, OUT); im.line(21, 14, 23, 16, OUT)
    else:
        sp.eyes(im, eye, 9, 13)
        sp.eyes(im, eye, 19, 13)
    if mouth == 'open':
        im.rect(14, 23, 18, 25, OUT)
        im.hline(15, 17, 25, RED[3])
    im.hline(7, 9, 19, BLUSH); im.hline(23, 25, 19, BLUSH)
    return im if raw else outline(im)


def maneki(eye='happy', mouth='smile', raw=False):
    im = Img(S, S)
    white = CREAM[1:] + [IVORY]
    _ear(im, [(6, 13), (7, 3), (14, 9)], white, PINK[2], [(8, 10), (8.5, 6), (11.5, 9)])
    _ear(im, [(26, 13), (25, 3), (18, 9)], white, PINK[2], [(24, 10), (23.5, 6), (20.5, 9)])
    shade_ellipse(im, 16, 18, 12, 10.5, white)
    # calico patch
    shade_ellipse(im, 22, 11, 4, 3, ORANGE[1:4], rim=False, mask=lambda x, y: im.solid(x, y))
    # red collar + gold bell
    for x in range(6, 27):
        for y in (26, 27):
            if im.solid(x, y):
                im.set(x, y, RED[3] if y == 26 else RED[1])
    shade_ellipse(im, 16, 28.5, 2.6, 2.4, GOLD[1:], rim=False)
    im.set(16, 29, GOLD[0])
    _face(im, 16, 15, gap=9, kind='happy' if eye == 'open' else eye)
    if mouth == 'open':
        im.rect(15, 20, 17, 22, OUT)
        im.hline(15, 17, 22, RED[3])
    else:
        _smile(im, 16, 20)
    # whiskers
    im.hline(3, 6, 19, WOOD[3]); im.hline(26, 29, 19, WOOD[3])
    return im if raw else outline(im)


def kappa(eye='open', mouth='smile', raw=False):
    im = Img(S, S)
    green = GREEN[1:6]
    shade_ellipse(im, 16, 18, 12, 11, green)
    # the water dish on top
    shade_ellipse(im, 16, 8.5, 7.5, 2.8, CREAM[1:], rim=False)
    im.hline(11, 21, 8, SKY[1])
    im.hline(12, 20, 7, SKY[2])
    # hair fringe
    for x in range(6, 27, 2):
        if im.solid(x, 11):
            im.set(x, 11, GREEN[0]); im.set(x, 12, GREEN[0])
    # beak
    fill_poly(im, [(12, 20), (20, 20), (18.5, 24), (13.5, 24)], ORANGE[2])
    im.hline(13, 19, 22, ORANGE[0])
    im.hline(12, 20, 20, ORANGE[3])
    sp.eyes(im, eye, 9, 14)
    sp.eyes(im, eye, 19, 14)
    if mouth == 'open':
        im.hline(13, 19, 22, RED[0])
        im.hline(14, 18, 23, RED[1])
    im.hline(6, 8, 19, BLUSH); im.hline(24, 26, 19, BLUSH)
    return im if raw else outline(im)


def tengu():
    im = Img(S, S)
    # small black cap (tokin)
    im2 = Img(S, S)
    shade_ellipse(im, 16, 18, 11.5, 11, RED)
    shade_ellipse(im2, 16, 6.5, 3.5, 3, [INDIGO[0], INDIGO[1], INDIGO[2]], rim=False)
    im.blit(im2, 0, 0)
    # bushy white brows
    im.line(8, 12, 13, 13, IVORY, 2); im.line(19, 13, 24, 12, IVORY, 2)
    sp.eyes(im, 'open', 9, 15)
    sp.eyes(im, 'open', 19, 15)
    # the long nose, pointing down-right
    fill_poly(im, [(14.5, 17), (18, 17), (25, 25), (23.5, 26.5)], RED[4])
    im.line(16, 18, 24, 25, RED[5])
    im.set(24, 26, RED[2]); im.set(23, 26, RED[2])
    # white beard
    for (x, y) in ((11, 25), (12, 26), (13, 27), (14, 27), (15, 28), (16, 28), (12, 27), (14, 28)):
        im.set(x, y, CREAM[3])
    return outline(im)


def sakura():
    im = Img(S, S)
    shade_ellipse(im, 16, 19, 11.5, 10, PINK, light=(-0.45, -0.75, 0.5))
    # five-petal blossom on the head
    for k in range(5):
        a = math.radians(-90 + k * 72)
        shade_ellipse(im, 16 + 4 * math.cos(a), 8 + 3.6 * math.sin(a), 2.6, 2.6, PINK[2:], rim=False)
    shade_ellipse(im, 16, 8, 1.6, 1.6, GOLD[2:], rim=False)
    sp.eyes(im, 'open', 12, 16, tall=True)
    sp.eyes(im, 'open', 19, 16, tall=True)
    im.hline(8, 10, 20, BLUSH2); im.hline(22, 24, 20, BLUSH2)
    _smile(im, 16, 21)
    return outline(im)


def avatars():
    """Index order matters: it is the character / avatar id used by the game (CharacterRegistry).
    The roster lives in art_chars.py."""
    import art_chars
    return art_chars.avatars()


# --------------------------------------------------------------------------- icons (16x16)
def _icon(draw):
    im = Img(16, 16)
    draw(im)
    return outline(im)


def icons():
    I = IVORY

    def crown(im):
        fill_poly(im, [(2, 12.5), (2, 5), (5.5, 8.5), (8, 3), (10.5, 8.5), (14, 5), (14, 12.5)], GOLD[3])
        im.hline(2, 13, 12, GOLD[1]); im.hline(2, 13, 11, GOLD[2])
        im.set(8, 6, RED[4]); im.set(4, 10, GOLD[4]); im.set(11, 10, GOLD[4]); im.set(7, 5, GOLD[4])

    def lock(im):
        for a in range(180, 361, 8):
            r = math.radians(a)
            for rr in (3.0, 3.8):
                im.set(int(round(7.5 + rr * math.cos(r))), int(round(7 + rr * math.sin(r))), CREAM[1])
        im.vline(4, 7, 8, CREAM[1]); im.vline(11, 7, 8, CREAM[1])
        im.rect(3, 8, 12, 14, BRASS[3])
        im.hline(3, 12, 8, BRASS[4]); im.hline(3, 12, 14, BRASS[1])
        im.rect(7, 10, 8, 12, BRASS[0])

    def lan(im):
        for rad, col in ((7.5, ICE[3]), (4.8, ICE[2])):
            for a10 in range(2150, 3260, 15):
                r = math.radians(a10 / 10.0)
                for rr in (rad, rad + 0.9):
                    im.set(int(round(7.5 + rr * math.cos(r))), int(round(12.5 + rr * math.sin(r))), col)
        im.rect(7, 11, 8, 12, ICE[4])

    def bars(n, col):
        def draw(im):
            for k in range(3):
                h = 4 + k * 3
                c = col if k < n else WOOD[2]
                im.rect(3 + k * 4, 14 - h, 5 + k * 4, 13, c)
        return draw

    def offline(im):
        bars(0, WOOD[2])(im)
        im.line(9, 2, 14, 7, RED[3], 2); im.line(14, 2, 9, 7, RED[3], 2)

    def eye(im):
        for x in range(2, 14):
            t = (x - 7.5) / 6.0
            h = int(round(3.4 * math.sqrt(max(0.0, 1 - t * t))))
            im.vline(x, 8 - h, 7 + h, IVORY)
        shade_ellipse(im, 8, 7.5, 2.6, 2.6, INDIGO[1:], rim=False)
        im.set(7, 7, OUT); im.set(8, 7, OUT); im.set(7, 6, IVORY)

    def trophy(im):
        fill_poly(im, [(4, 2), (12, 2), (11, 7), (8.5, 9), (7.5, 9), (5, 7)], GOLD[3])
        im.vline(4, 3, 5, GOLD[1]); im.set(3, 3, GOLD[2]); im.set(3, 4, GOLD[2]); im.set(12, 3, GOLD[2]); im.set(12, 4, GOLD[2])
        im.rect(7, 9, 8, 11, GOLD[1])
        im.rect(5, 12, 10, 13, WOOD[4]); im.hline(5, 10, 12, WOOD[6])
        im.set(6, 3, GOLD[4]); im.set(6, 4, GOLD[4])

    def person(im):
        shade_ellipse(im, 8, 5, 3.3, 3.3, CREAM[1:], rim=False)
        fill_poly(im, [(3, 14), (4, 10), (8, 8.5), (12, 10), (13, 14)], RED[3])
        im.hline(4, 12, 13, RED[1])

    return {'crown': _icon(crown), 'lock': _icon(lock), 'lan': _icon(lan), 'bars_1': _icon(bars(1, RED[4])),
            'bars_2': _icon(bars(2, GOLD[3])), 'bars_3': _icon(bars(3, GREEN[4])), 'offline': _icon(offline),
            'eye': _icon(eye), 'trophy': _icon(trophy), 'person': _icon(person)}
