"""The rest of the game art: remaining items, character hit/cheer/sad, FX, icons, cards."""
import math
from pxlib import *
import sprites as sp

S = 32


def dissolve(img, t):
    """Pixel-dissolve: drop pixels in Bayer order. t in 0..1."""
    o = img.copy()
    for y in range(img.h):
        for x in range(img.w):
            if img.p[y][x][3] and bayer(x, y) < t:
                o.p[y][x] = CLEAR
    return o


def prep(im, **kw):
    return sp.prep(im, **kw)


# --------------------------------------------------------------------------- character extras
def char_hit(base_fn):
    d = base_fn('hurt')
    return [prep(tint(d, IVORY, 0.7), sx=1.04, sy=1.04),
            prep(tint(d, IVORY, 0.35), shear=-0.14),
            prep(d, shear=0.14),
            prep(dissolve(d, 0.28), sx=0.85, sy=0.85, shear=-0.1),
            prep(dissolve(d, 0.6), sx=0.6, sy=0.6),
            prep(dissolve(d, 0.88), sx=0.35, sy=0.35)]


def char_cheer(happy, open_mouth):
    out = []
    for dy, sx, sy in ((0, 1.04, 0.94), (-4, 0.96, 1.06), (-7, 0.95, 1.07), (-3, 1.0, 1.0)):
        f = prep(happy, sx=sx, sy=sy, dy=dy)
        if dy < -3:
            sp.sparkle(f, 5, 8)
            sp.sparkle(f, 27, 10)
        out.append(f)
    return out


def daruma_hit():
    return char_hit(lambda e: sp.daruma(e, 'open'))


def mochi_hit():
    return char_hit(lambda e: sp.mochi(e, 'o'))


def daruma_cheer():
    return char_cheer(sp.daruma('happy', 'open'), True)


def mochi_cheer():
    return char_cheer(sp.mochi('happy', 'o'), True)


def daruma_sad():
    return [prep(sp.daruma('closed', 'open'), shear=-0.07, sy=0.96)]


def mochi_sad():
    return [prep(sp.mochi('closed', 'o'), sx=1.06, sy=0.9)]


# --------------------------------------------------------------------------- Laser gun
def laser(glow=0):
    im = Img(S, S)
    fill_poly(im, [(8, 18), (15, 18), (14, 29), (8.5, 29)], WOOD[4])
    for y in range(18, 30):
        for x in range(7, 17):
            if im.solid(x, y):
                if not im.solid(x - 1, y):
                    im.set(x, y, WOOD[6])
                elif not im.solid(x + 1, y) or not im.solid(x, y + 1):
                    im.set(x, y, WOOD[2])
    for y in (22, 25):
        for x in range(9, 14):
            if im.solid(x, y) and im.get(x, y) == WOOD[4]:
                im.set(x, y, WOOD[2])
    shade_ellipse(im, 14, 13.5, 11.5, 6.0, INDIGO[1:], light=(-0.4, -0.8, 0.5))
    for bx in (5, 6, 19, 20):
        for y in range(8, 18):
            if im.solid(bx, y):
                im.set(bx, y, GOLD[3] if bx in (5, 19) else GOLD[1])
    for y, c in ((11, BRASS[4]), (12, BRASS[3]), (13, BRASS[3]), (14, BRASS[2]), (15, BRASS[1])):
        im.hline(22, 28, y, c)
    im.rect(29, 12, 30, 14, ICE[2])
    im.set(29, 12, IVORY)
    for p in ((6, 17), (7, 17)):
        pass
    fill_poly(im, [(13.5, 3.5), (16.6, 6.8), (13.5, 10), (10.4, 6.8)], ICE[3])
    im.set(12, 6, IVORY); im.set(12, 5, ICE[4]); im.set(14, 8, ICE[1])
    im.rect(8, 12, 9, 13, IVORY); im.set(9, 13, OUT)
    im.rect(13, 12, 14, 13, IVORY); im.set(14, 13, OUT)
    im.set(10, 15, RED[0]); im.set(11, 16, RED[0]); im.set(12, 15, RED[0])
    im.hline(16, 17, 14, BLUSH2)
    if glow:
        for k in range(glow):
            im.set(31, 13 - k % 2, IVORY if k % 2 == 0 else ICE[3])
        sp.sparkle(im, 29, 8 - glow % 2)
    return im


def laser_idle():
    return [prep(laser(0)), prep(laser(0), dy=-1), prep(laser(1), dy=-1), prep(laser(0), dy=0)]


def laser_act():
    out = []
    for i, (dx, g, tn) in enumerate(((0, 1, 0.0), (0, 2, 0.15), (0, 3, 0.35), (-2, 3, 0.7), (-1, 2, 0.3), (0, 0, 0.0))):
        out.append(prep(tint(laser(g), ICE[4], tn), dx=dx))
    return out


# --------------------------------------------------------------------------- Shield
def shield(glint=0):
    im = Img(S, S)
    shade_ellipse(im, 16, 16.5, 12.5, 12.5, GOLD, light=(-0.5, -0.7, 0.5))
    shade_ellipse(im, 16, 16.5, 10.2, 10.2, INDIGO[1:], light=(-0.5, -0.7, 0.5), rim=False)
    for k in range(5):
        a = math.radians(-90 + 72 * k)
        cx, cy = 16 + 4.6 * math.cos(a), 16.5 + 4.6 * math.sin(a)
        shade_ellipse(im, cx, cy, 2.4, 2.4, GOLD[1:], light=(-0.5, -0.7, 0.5), rim=False)
    shade_ellipse(im, 16, 16.5, 2.3, 2.3, [GOLD[3], GOLD[4], IVORY], rim=False)
    for k in range(4):
        a = math.radians(45 + 90 * k)
        im.set(int(16 + 11.4 * math.cos(a)), int(16.5 + 11.4 * math.sin(a)), GOLD[4])
    ga = math.radians(205 + glint * 38)
    for d in (9.4, 10.2):
        for da in (-0.14, 0, 0.14):
            im.set(int(round(16 + d * math.cos(ga + da))), int(round(16.5 + d * math.sin(ga + da))), IVORY)
    return im


def shield_idle():
    return [prep(shield(0)), prep(shield(1), dy=-1), prep(shield(2), dy=-1), prep(shield(3))]


def shield_act():
    out = []
    for i, (s, tn) in enumerate(((1.0, 0.0), (1.08, 0.35), (1.14, 0.6), (1.1, 0.4), (1.04, 0.2), (1.0, 0.0))):
        out.append(prep(tint(shield(i), ICE[4], tn), sx=s, sy=s))
    return out


# --------------------------------------------------------------------------- Swap
def swap(phase=0.0, sparks=0):
    im = Img(S, S)
    cx, cy, R = 15.5, 16.0, 9.4

    def arc(start, span, dark, mid, light):
        for y in range(S):
            for x in range(S):
                dx, dy = x + 0.5 - cx, y + 0.5 - cy
                r = math.hypot(dx, dy)
                if abs(r - R) <= 2.2:
                    ang = math.degrees(math.atan2(dy, dx)) % 360
                    rel = (ang - start) % 360
                    if rel <= span:
                        lum = -(dx * 0.5 + dy * 0.8) / max(r, 1)
                        edge = abs(r - R) > 1.3
                        if edge and lum < 0.2:
                            c = dark
                        elif lum > 0.35 and not edge:
                            c = light
                        else:
                            c = mid
                        im.set(x, y, c)
        e = math.radians(start + span)
        tx, ty = -math.sin(e), math.cos(e)
        px, py = cx + R * math.cos(e), cy + R * math.sin(e)
        tip = (px + tx * 6.0, py + ty * 6.0)
        b1 = (px + 4.6 * math.cos(e), py + 4.6 * math.sin(e))
        b2 = (px - 4.6 * math.cos(e), py - 4.6 * math.sin(e))
        fill_poly(im, [tip, b1, b2], mid)

    arc(phase, 150, GREEN[1], GREEN[3], GREEN[5])
    arc(phase + 180, 150, ORANGE[0], ORANGE[2], ORANGE[4])
    im.set(15, 15, GOLD[4]); im.set(16, 16, GOLD[3]); im.set(15, 16, GOLD[3]); im.set(16, 15, GOLD[4])
    if sparks:
        sp.sparkle(im, 4 + sparks * 3, 5)
        sp.sparkle(im, 27 - sparks * 2, 26)
    return im


def swap_idle():
    return [prep(swap(0, 0)), prep(swap(45, 1), dy=-1), prep(swap(90, 2)), prep(swap(135, 3), dy=-1)]


def swap_act():
    return [prep(swap(160 * i, i % 4), sx=1 + 0.05 * (i % 3), sy=1 + 0.05 * (i % 3)) for i in range(6)]


# --------------------------------------------------------------------------- Freeze crystal
def freeze(sparkle=0, eyes='open'):
    im = Img(S, S)
    pts = [(16, 3), (23.5, 9), (23.5, 21), (16, 29), (8.5, 21), (8.5, 9)]
    fill_poly(im, pts, ICE[1])
    for y in range(S):
        for x in range(S):
            if not im.solid(x, y):
                continue
            xm = x + 0.5
            left = xm < 16
            top = (y + 0.5) < 14 - abs(xm - 16) * 0.75
            if top:
                c = ICE[3] if left else ICE[2]
            else:
                c = ICE[2] if left else ICE[1]
            if (not im.solid(x + 1, y) or not im.solid(x, y + 1)) and xm > 16:
                c = ICE[0]
            im.set(x, y, c)
    for y in range(S):
        for x in range(S):
            if im.solid(x, y) and not im.solid(x - 1, y) and x < 16:
                im.set(x, y, IVORY)
    im.vline(16, 14, 28, ICE[3])
    if eyes == 'open':
        for ex in (12, 18):
            im.rect(ex, 16, ex + 1, 18, OUT)
            im.set(ex, 16, IVORY)
    else:
        im.hline(12, 13, 17, OUT); im.hline(18, 19, 17, OUT)
    im.set(15, 21, RED[1]); im.set(16, 22, RED[1]); im.set(17, 21, RED[1])
    im.hline(10, 11, 20, BLUSH); im.hline(20, 21, 20, BLUSH)
    pos = [[(4, 8), (27, 22)], [(26, 7), (5, 24)], [(5, 15), (27, 12)], [(27, 27), (6, 5)]][sparkle % 4]
    for (x, y) in pos:
        sp.sparkle(im, x, y)
    return im


def freeze_idle():
    return [prep(freeze(0), dy=0), prep(freeze(1), dy=-1), prep(freeze(2), dy=0), prep(freeze(3, 'closed'), dy=-1)]


def freeze_act():
    out = []
    for i, (s, tn) in enumerate(((1.0, 0.0), (1.1, 0.25), (1.2, 0.5), (1.26, 0.75), (1.16, 0.4), (1.06, 0.15))):
        out.append(prep(tint(freeze(i), IVORY, tn), sx=s, sy=s))
    return out


# --------------------------------------------------------------------------- FX
def shield_fx(i, n=4, size=48):
    im = Img(size, size)
    c = size / 2.0 - 0.5
    R = 19 + (i % 2)
    rot = i * 90 + 30
    for y in range(size):
        for x in range(size):
            dx, dy = x - c, y - c
            d = math.hypot(dx, dy)
            if R - 1.3 <= d <= R + 0.9:
                im.set(x, y, ICE[3])
            elif d < R - 1.3 and bayer(x, y) < 0.10 + 0.03 * i:
                im.set(x, y, ICE[2])
            if R - 2.6 <= d <= R + 0.9:
                ang = math.degrees(math.atan2(dy, dx)) % 360
                if (ang - rot) % 360 < 38 or (ang - rot - 180) % 360 < 16:
                    im.set(x, y, IVORY)
    return im


def frost_fx(i, n=5, size=48):
    im = Img(size, size)
    c = size / 2.0
    t = (i + 1) / float(n)
    for y in range(size):
        for x in range(size):
            d = math.hypot(x + 0.5 - c, y + 0.5 - c)
            if d < 5 + 17 * t and bayer(x, y) < 0.34 * (1 - 0.45 * t):
                im.set(x, y, ICE[2])
    for k in range(8):
        a = math.radians(k * 45 + 22.5)
        ln = 4 + 19 * t * (1.0 if k % 2 == 0 else 0.7)
        tipx, tipy = c + ln * math.cos(a), c + ln * math.sin(a)
        wx, wy = -math.sin(a) * 2.6, math.cos(a) * 2.6
        fill_poly(im, [(tipx, tipy), (c + wx, c + wy), (c - wx, c - wy)], ICE[3] if k % 2 == 0 else ICE[2])
        im.set(int(c + (ln * 0.55) * math.cos(a)), int(c + (ln * 0.55) * math.sin(a)), IVORY)
    shade_ellipse(im, c, c, 2 + 3 * t, 2 + 3 * t, [ICE[2], ICE[3], ICE[4], IVORY], rim=False)
    return outline(im, ICE[0]) if i < 2 else im


def spark_frames(n=4):
    out = []
    for i in range(n):
        im = Img(16, 16)
        sp.sparkle(im, 8, 8, big=i in (1, 2))
        if i == 3:
            im = Img(16, 16)
            im.set(8, 8, GOLD[3])
        out.append(im)
    return out


def petals():
    """Confetti: 4 sakura petals + 2 gold flecks, 8x8 each."""
    out = []
    for k in range(4):
        im = Img(8, 8)
        pts = [[(3, 1), (4, 1), (2, 2), (3, 2), (4, 2), (5, 2), (3, 3), (4, 3), (3, 4)],
               [(2, 2), (3, 2), (3, 3), (4, 3), (4, 4), (5, 4), (3, 4), (2, 3)],
               [(4, 1), (3, 2), (4, 2), (5, 2), (3, 3), (4, 3), (4, 4), (3, 5)],
               [(2, 3), (3, 3), (4, 3), (5, 3), (3, 4), (4, 4), (4, 2), (3, 2)]][k]
        for (x, y) in pts:
            im.set(x, y, PINK[2])
        for (x, y) in pts[:3]:
            im.set(x, y, PINK[3])
        im.set(*pts[-1], PINK[1])
        out.append(im)
    for k in range(2):
        im = Img(8, 8)
        im.rect(3, 3, 4, 4, GOLD[3])
        im.set(3, 3, GOLD[4])
        im.set(4, 4, GOLD[1])
        out.append(im)
    return strip(out)


def card_back():
    im = Img(48, 64, INDIGO[2])
    for y in range(64):
        for x in range(48):
            if ((x + y) % 8 == 0) or ((x - y) % 8 == 0):
                im.set(x, y, INDIGO[3])
    for x in range(4, 44):
        im.set(x, 4, GOLD[3]); im.set(x, 59, GOLD[2])
    for y in range(4, 60):
        im.set(4, y, GOLD[3]); im.set(43, y, GOLD[2])
    q = ["01110", "10001", "00001", "00110", "00100", "00000", "00100"]
    for j, row in enumerate(q):
        for i, ch in enumerate(row):
            if ch == '1':
                im.rect(16 + i * 3, 20 + j * 3, 18 + i * 3, 22 + j * 3, GOLD[4])
                im.rect(17 + i * 3, 21 + j * 3, 18 + i * 3, 22 + j * 3, GOLD[2])
    for (x, y) in ((8, 8), (39, 8), (8, 55), (39, 55)):
        im.rect(x - 1, y - 1, x + 1, y + 1, GOLD[4])
    return outline(im)


def card_front():
    im = Img(48, 64, CREAM[3])
    for y in range(64):
        for x in range(48):
            if bayer(x, y) < 0.08:
                im.set(x, y, CREAM[2])
    for x in range(3, 45):
        im.set(x, 3, INDIGO[2]); im.set(x, 60, INDIGO[2])
    for y in range(3, 61):
        im.set(3, y, INDIGO[2]); im.set(44, y, INDIGO[2])
    for (x, y) in ((3, 3), (44, 3), (3, 60), (44, 60)):
        im.rect(x - 1, y - 1, x + 1, y + 1, INDIGO[3])
    return outline(im)


# --------------------------------------------------------------------------- icons (16x16)
def _icon(draw):
    im = Img(16, 16)
    draw(im)
    return outline(im)


def icons():
    I = IVORY

    def pause(im):
        im.rect(4, 3, 6, 12, I); im.rect(9, 3, 11, 12, I)

    def play(im):
        fill_poly(im, [(4, 2.5), (13, 8), (4, 13.5)], I)

    def back(im):
        im.line(10, 3, 4, 8, I, 2); im.line(4, 8, 10, 13, I, 2); im.hline(5, 12, 8, I)

    def close(im):
        im.line(3, 3, 12, 12, I, 2); im.line(12, 3, 3, 12, I, 2)

    def check(im):
        im.line(3, 8, 6, 11, I, 2); im.line(6, 11, 13, 3, I, 2)

    def home(im):
        fill_poly(im, [(8, 2), (14, 8), (2, 8)], RED[3])
        im.rect(4, 8, 11, 13, CREAM[3]); im.rect(7, 10, 8, 13, WOOD[4])

    def retry(im):
        for a in range(40, 330, 10):
            r = math.radians(a)
            im.set(int(round(7.5 + 5 * math.cos(r))), int(round(7.5 + 5 * math.sin(r))), I)
            im.set(int(round(7.5 + 4 * math.cos(r))), int(round(7.5 + 4 * math.sin(r))), I)
        fill_poly(im, [(10, 1), (14.5, 6.5), (8, 7)], I)

    def sound(im):
        im.rect(2, 6, 4, 9, I); fill_poly(im, [(4, 6), (8, 3), (8, 12), (4, 9)], I)
        im.line(10, 5, 10, 10, I); im.line(12, 3, 12, 12, I)

    def mute(im):
        im.rect(2, 6, 4, 9, I); fill_poly(im, [(4, 6), (8, 3), (8, 12), (4, 9)], I)
        im.line(10, 5, 14, 10, RED[3], 2); im.line(14, 5, 10, 10, RED[3], 2)

    def info(im):
        im.rect(7, 2, 8, 3, I); im.rect(7, 6, 8, 13, I); im.set(6, 6, I)

    def bolt(im):
        fill_poly(im, [(9.5, 1), (3.5, 8.5), (7.5, 8.5), (5.5, 15), (12.5, 6.5), (8.5, 6.5), (11, 1)], GOLD[3])
        im.set(6, 8, GOLD[4]); im.set(9, 3, GOLD[4]); im.set(9, 7, GOLD[1])

    def snow(im):
        im.vline(7, 2, 13, ICE[3]); im.hline(2, 13, 7, ICE[3]); im.line(3, 3, 12, 12, ICE[2]); im.line(12, 3, 3, 12, ICE[2])

    def heart(im):
        for y in range(16):
            for x in range(16):
                u, v = (x - 7.5) / 6.6, (7.0 - y) / 6.3
                if (u * u + v * v - 1) ** 3 - u * u * v ** 3 <= 0:
                    im.set(x, y, RED[3])
        shade_edges = [(x, y) for y in range(16) for x in range(16)]
        for (x, y) in shade_edges:
            if im.get(x, y) == RED[3] and (not im.solid(x + 1, y) or not im.solid(x, y + 1)):
                im.set(x, y, RED[1])
        im.set(4, 4, RED[5]); im.set(5, 3, RED[5]); im.set(4, 5, RED[5])

    def heart_empty(im):
        heart(im)
        for y in range(16):
            for x in range(16):
                if im.solid(x, y):
                    im.set(x, y, WOOD[3] if im.get(x, y) != RED[1] else WOOD[1])

    return {'pause': _icon(pause), 'play': _icon(play), 'back': _icon(back), 'close': _icon(close),
            'check': _icon(check), 'home': _icon(home), 'retry': _icon(retry), 'sound': _icon(sound),
            'mute': _icon(mute), 'info': _icon(info), 'bolt': _icon(bolt), 'snow': _icon(snow),
            'heart': _icon(heart), 'heart_empty': _icon(heart_empty)}
