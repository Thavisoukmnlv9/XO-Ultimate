"""Tea-house background, wooden XO board and scene composite (640x360 game px)."""
import math
import random
from pxlib import *
import sprites as sp

W, H = 640, 360
LIP = 124          # y of the table edge
BOARD_N, CELL, GAP, FRAME = 5, 34, 2, 14


# --------------------------------------------------------------------------- props
def teapot():
    t = Img(28, 22)
    shade_ellipse(t, 12, 13, 9, 6.6, CREAM, light=(-0.5, -0.7, 0.5))
    for x in range(28):
        if t.solid(x, 12):
            t.set(x, 12, INDIGO[3])
        if t.solid(x, 13):
            t.set(x, 13, INDIGO[2])
    shade_ellipse(t, 12, 6.4, 4.6, 2.4, CREAM, rim=False)
    t.set(12, 3, INDIGO[3]); t.set(12, 4, INDIGO[2])
    for p in ((20, 11), (21, 10), (22, 9), (23, 9), (21, 11), (22, 10)):
        t.set(*p, CREAM[2])
    t.set(23, 8, CREAM[1])
    for p in ((3, 10), (2, 11), (2, 12), (3, 13), (4, 14)):
        t.set(*p, CREAM[1])
    t.set(3, 11, IVORY)
    return outline(t)


def cup():
    t = Img(11, 10)
    shade_ellipse(t, 5.5, 5.6, 4.8, 3.8, CREAM[1:], rim=False)
    t.hline(1, 9, 2, IVORY)
    t.hline(2, 8, 3, WOOD[5])
    t.hline(1, 9, 6, INDIGO[3])
    t.hline(2, 8, 7, INDIGO[2])
    return outline(t)


def bottle(ramp, label=True):
    t = Img(12, 24)
    shade_ellipse(t, 6, 16, 4.8, 6.4, ramp, light=(-0.6, -0.5, 0.5))
    for y in range(3, 11):
        for x in (5, 6, 7):
            t.set(x, y, ramp[2] if x == 5 else (ramp[1] if x == 6 else ramp[0]))
    t.hline(4, 8, 2, RED[2]); t.hline(4, 8, 3, RED[1])
    if label:
        t.rect(4, 13, 8, 18, CREAM[3])
        t.set(5, 14, WOOD[1]); t.set(7, 15, WOOD[1]); t.set(5, 16, WOOD[1])
    return outline(t)


def bonsai():
    t = Img(30, 28)
    fill_poly(t, [(8, 19), (22, 19), (20, 26), (10, 26)], WOOD[4])
    t.hline(8, 21, 19, WOOD[6]); t.vline(9, 20, 25, WOOD[5]); t.vline(20, 20, 25, WOOD[2])
    t.hline(10, 19, 25, WOOD[2])
    for (cx, cy, rx, ry) in ((9, 12, 6, 4.2), (20, 11, 6, 4.4), (15, 6, 6.4, 4.6), (14, 13, 5, 3.6)):
        shade_ellipse(t, cx, cy, rx, ry, GREEN[1:6], light=(-0.4, -0.8, 0.5))
    for p in ((6, 13), (17, 4), (23, 10)):
        t.set(*p, PINK[2])
    t.vline(15, 14, 19, WOOD[2])
    return outline(t)


def cat():
    t = Img(38, 18)
    shade_ellipse(t, 16, 11, 13.5, 5.8, [ORANGE[0], ORANGE[1], ORANGE[2], ORANGE[3]], light=(-0.4, -0.8, 0.5))
    for x in (9, 12, 15, 18, 21):
        for y in (6, 7):
            if t.solid(x, y):
                t.set(x, y, ORANGE[0])
    shade_ellipse(t, 22, 14, 6, 2.6, CREAM[2:], rim=False)
    shade_ellipse(t, 29, 10.6, 5.6, 4.6, [ORANGE[0], ORANGE[1], ORANGE[2], ORANGE[3]], light=(-0.4, -0.8, 0.5))
    fill_poly(t, [(25, 7.5), (25.5, 3.4), (28.8, 6)], ORANGE[2])
    fill_poly(t, [(33.8, 6), (34.6, 3.4), (31.2, 6.6)], ORANGE[1])
    t.set(26, 5, PINK[2]); t.set(33, 5, PINK[1])
    t.hline(27, 28, 11, OUT); t.hline(31, 32, 11, OUT)
    t.set(30, 12, PINK[1])
    for p in ((3, 12), (2, 13), (3, 14), (5, 15), (8, 15)):
        t.set(*p, ORANGE[1])
    t.set(2, 12, ORANGE[2])
    return outline(t)


def tray():
    t = Img(46, 14)
    shade_ellipse(t, 23, 7, 22, 5.6, RED[1:], light=(-0.3, -0.9, 0.4), rim=False)
    shade_ellipse(t, 23, 6.2, 19.5, 4, RED[0:4], light=(-0.3, -0.9, 0.4), rim=False)
    for y in range(14):
        for x in range(46):
            if t.solid(x, y) and ((x - 23) / 22.0) ** 2 + ((y - 7) / 5.6) ** 2 > 0.78 and y < 7:
                t.set(x, y, GOLD[3])
    return outline(t)


# --------------------------------------------------------------------------- scenery
def blossom(im, cx, cy, r, seed):
    """A cherry-blossom cluster: a dark rose mass with small hand-placed 5-pixel flowers on top."""
    rnd = random.Random(seed)
    for y in range(int(cy - r) - 1, int(cy + r) + 2):
        for x in range(int(cx - r) - 1, int(cx + r) + 2):
            if math.hypot(x - cx, (y - cy) * 1.1) <= r - 1 + rnd.random() * 1.3:
                im.set(x, y, PINK[0] if (y - cy) > r * 0.2 else PINK[1])
    pts = []
    for _ in range(int(r * r / 2.2) + 3):
        a, d = rnd.uniform(0, math.tau), r * math.sqrt(rnd.random()) * 0.95
        pts.append((int(cx + d * math.cos(a)), int(cy + d * math.sin(a) * 0.9)))
    for (x, y) in sorted(pts, key=lambda p: p[1]):
        lit = (cy - y) / float(r) + (cx - x) / (2.0 * r)
        petal = PINK[3] if lit > -0.1 else PINK[2]
        im.set(x, y - 1, petal); im.set(x - 1, y, petal); im.set(x + 1, y, PINK[2]); im.set(x, y + 1, PINK[1])
        im.set(x, y, PINK[4] if lit > 0.05 else PINK[3])
    for _ in range(int(r)):
        x, y = int(cx + rnd.uniform(-r - 4, r + 4)), int(cy + rnd.uniform(-r - 4, r + 6))
        if not im.solid(x, y):
            im.set(x, y, PINK[3]); im.set(x + 1, y, PINK[2])


def roof(im, x0, x1, ytop, ybase):
    fill_poly(im, [(x0 + 7, ytop), (x1 - 7, ytop), (x1, ybase), (x0, ybase)], ROOF[1])
    for y in range(ytop, ybase + 1):
        if (y - ytop) % 3 == 2:
            for x in range(x0, x1 + 1):
                if im.get(x, y) == ROOF[1]:
                    im.set(x, y, ROOF[0])
        elif (y - ytop) % 3 == 0:
            for x in range(x0, x1 + 1):
                if im.get(x, y) == ROOF[1] and (x + y) % 5 == 0:
                    im.set(x, y, ROOF[2])
    im.hline(x0 + 5, x1 - 5, ytop - 1, ROOF[0])
    im.hline(x0 + 6, x1 - 6, ytop - 2, ROOF[2])
    im.hline(x0 - 1, x1 + 1, ybase + 1, OUT)


def window(im, x0=24, y0=16, x1=194, y1=104):
    # outdoors
    for y in range(y0, y1 + 1):
        t = (y - y0) / float(y1 - y0)
        for x in range(x0, x1 + 1):
            i = max(0, min(3, int(t * 3.4 + (bayer(x, y) - 0.5) * 0.9)))
            im.set(x, y, SKY[i])
    for (cx, cy, rx, ry) in ((120, 38, 22, 5), (152, 30, 14, 3.4), (60, 30, 12, 3)):
        shade_ellipse(im, cx, cy, rx, ry, [SKY[2], SKY[3], CREAM[4]], rim=False)
    # village rooftops
    for hx0, hx1, top in ((96, 168, 78), (150, 200, 84), (20, 60, 86)):
        im.rect(hx0 + 8, top + 8, hx1 - 8, y1, CREAM[1])
        im.rect(hx0 + 8, top + 8, hx1 - 8, top + 9, CREAM[0])
        roof(im, hx0, hx1, top, top + 8)
    im.rect(x0, y1 - 3, x1, y1, ROOF[0])
    # sakura branch
    for (a, b, c, d, th) in ((x0 - 4, y1 - 6, x0 + 28, y0 + 52, 3), (x0 + 28, y0 + 52, x0 + 62, y0 + 40, 2),
                             (x0 + 62, y0 + 40, x0 + 100, y0 + 28, 2), (x0 + 40, y0 + 48, x0 + 56, y0 + 66, 2),
                             (x0 + 84, y0 + 33, x0 + 98, y0 + 48, 1), (x0 + 28, y0 + 52, x0 + 18, y0 + 26, 2)):
        im.line(a, b - 1, c, d - 1, WOOD[1], thick=th + 2)
        im.line(a, b, c, d, WOOD[2], thick=th + 1)
        im.line(a, b - 1, c, d - 1, WOOD[4], thick=max(1, th - 1))
    for i, (bx, by, r) in enumerate(((x0 + 14, y0 + 24, 12), (x0 + 30, y0 + 12, 9), (x0 + 50, y0 + 36, 13),
                                     (x0 + 72, y0 + 28, 10), (x0 + 98, y0 + 22, 14), (x0 + 24, y0 + 52, 9),
                                     (x0 + 58, y0 + 66, 8), (x0 + 114, y0 + 38, 9), (x0 + 10, y0 + 4, 7))):
        blossom(im, bx, by, r, 100 + i)
    for (px_, py_) in ((x0 + 90, y0 + 62), (x0 + 120, y0 + 56), (x0 + 140, y0 + 30), (x0 + 70, y0 + 74)):
        im.set(px_, py_, PINK[3]); im.set(px_ + 1, py_ + 1, PINK[2])
    # mullions
    mx = (x0 + x1) // 2
    my = y0 + 44
    for (rx0, ry0, rx1, ry1) in ((mx - 1, y0, mx + 1, y1), (x0, my - 1, x1, my + 1)):
        im.rect(rx0, ry0, rx1, ry1, WOOD[3])
    im.vline(mx - 1, y0, y1, WOOD[5]); im.hline(x0, x1, my - 1, WOOD[5])
    im.vline(mx + 1, y0, y1, WOOD[1]); im.hline(x0, x1, my + 1, WOOD[1])
    # frame + sill
    im.rect(x0 - 7, y0 - 7, x1 + 7, y0 - 1, WOOD[3]); im.rect(x0 - 7, y1 + 1, x1 + 7, y1 + 7, WOOD[3])
    im.rect(x0 - 7, y0 - 7, x0 - 1, y1 + 7, WOOD[3]); im.rect(x1 + 1, y0 - 7, x1 + 7, y1 + 7, WOOD[3])
    im.hline(x0 - 7, x1 + 7, y0 - 7, WOOD[6]); im.vline(x0 - 7, y0 - 7, y1 + 7, WOOD[6])
    im.hline(x0 - 6, x1 + 7, y0 - 2, WOOD[1]); im.vline(x0 - 2, y0 - 6, y1 + 6, WOOD[1])
    im.hline(x0 - 7, x1 + 7, y1 + 7, WOOD[1]); im.vline(x1 + 7, y0 - 7, y1 + 7, WOOD[1])
    im.rect(x0 - 10, y1 + 8, x1 + 10, y1 + 10, WOOD[6])
    im.hline(x0 - 10, x1 + 10, y1 + 8, WOOD[8]); im.hline(x0 - 10, x1 + 10, y1 + 11, WOOD[1])
    for (ox, oy, ex, ey) in ((x0 - 10, y0 - 7, x0 - 10, y1 + 11), (x1 + 10, y0 - 7, x1 + 10, y1 + 11)):
        pass


def doorway(im, x0=266, x1=382, y0=20, y1=LIP - 1):
    im.rect(x0 - 6, y0 - 6, x1 + 6, y1, WOOD[1])
    im.rect(x0 - 5, y0 - 5, x1 + 5, y1, WOOD[3])
    im.rect(x0, y0, x1, y1, WOOD[0])
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if bayer(x, y) < (y - y0) / float(y1 - y0) * 0.7:
                im.set(x, y, WOOD[1])
    for (gx, gy) in ((x0 + 30, y1 - 8), (x0 + 82, y1 - 14), (x0 + 60, y1 - 5)):
        im.set(gx, gy, GOLD[3]); im.set(gx + 1, gy, GOLD[2])
    im.hline(x0 - 5, x1 + 5, y0 - 5, WOOD[6]); im.vline(x0 - 5, y0 - 5, y1, WOOD[6])
    im.vline(x1 + 5, y0 - 5, y1, WOOD[0])
    # rod
    im.rect(x0 - 8, y0 + 2, x1 + 8, y0 + 4, WOOD[5])
    im.hline(x0 - 8, x1 + 8, y0 + 2, WOOD[8]); im.hline(x0 - 8, x1 + 8, y0 + 5, WOOD[1])
    im.rect(x0 - 10, y0, x0 - 8, y0 + 6, BRASS[3]); im.rect(x1 + 8, y0, x1 + 10, y0 + 6, BRASS[3])
    pw = (x1 - x0 + 1) // 4
    for i in range(4):
        px0 = x0 + i * pw + 1
        px1 = px0 + pw - 3
        py1 = y0 + 62 + (3 if i % 2 else 0)
        for y in range(y0 + 5, py1 + 1):
            for x in range(px0, px1 + 1):
                c = INDIGO[2]
                if y < y0 + 10:
                    c = INDIGO[3]
                elif y > py1 - 3:
                    c = INDIGO[1]
                elif (x - px0) % 7 == 0:
                    c = INDIGO[1]
                elif (x - px0) % 7 == 1:
                    c = INDIGO[3]
                elif ((x - px0) % 8 == 3 and (y - y0) % 8 == 3) or ((x - px0) % 8 == 7 and (y - y0) % 8 == 7):
                    c = CREAM[1]
                im.set(x, y, c)
        im.hline(px0, px1, y0 + 10, CREAM[2])
        im.hline(px0, px1, y0 + 11, CREAM[0])
        im.hline(px0, px1, y0 + 5, INDIGO[4])
        im.vline(px0 - 1, y0 + 5, py1, OUT); im.vline(px1 + 1, y0 + 5, py1, OUT)
        im.hline(px0, px1, py1 + 1, OUT)


def lantern(im, cx, top, phase=0):
    im.vline(cx, 0, top, WOOD[1])
    im.rect(cx - 8, top, cx + 8, top + 3, WOOD[2]); im.hline(cx - 8, cx + 8, top, WOOD[5])
    im.hline(cx - 8, cx + 8, top + 4, OUT)
    body = Img(W, H)
    cy, rx, ry = top + 24, 15, 19
    for y in range(cy - ry, cy + ry + 1):
        for x in range(cx - rx, cx + rx + 1):
            dx, dy = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
            d = dx * dx + dy * dy
            if d > 1:
                continue
            u = math.sqrt(d) + (bayer(x, y) - 0.5) * 0.08
            c = GOLD[4] if u < 0.30 else GOLD[3] if u < 0.52 else ORANGE[3] if u < 0.68 else ORANGE[2] if u < 0.82 else ORANGE[1] if u < 0.93 else ORANGE[0]
            body.set(x, y, c)
    for off in (-13, -6.5, 0, 6.5, 13):       # curved ribs
        for x in range(cx - rx + 1, cx + rx):
            dx = (x + 0.5 - cx) / rx
            yy = int(round(cy + off * math.sqrt(max(0.0, 1 - dx * dx)) * 1.0 + (off / 13.0) * 3 * (1 - abs(dx)) * 0))
            if body.solid(x, yy):
                body.set(x, yy, ORANGE[0] if abs(dx) > 0.55 else ORANGE[1])
    for k in (-0.5, 0.5):
        for y in range(cy - ry + 3, cy + ry - 2):
            x = int(round(cx + k * rx * math.sqrt(max(0.0, 1 - ((y - cy) / float(ry)) ** 2))))
            if body.solid(x, y):
                body.set(x, y, ORANGE[1])
    body = outline(body)
    im.blit(body, 0, 0, blend=False)
    im.rect(cx - 8, cy + ry - 1, cx + 8, cy + ry + 2, WOOD[1]); im.hline(cx - 8, cx + 8, cy + ry - 1, WOOD[4])
    im.hline(cx - 8, cx + 8, cy + ry + 3, OUT)
    for k in range(9):
        im.set(cx - 1 + (k % 2) * 0 + (1 if phase == 1 and k > 5 else 0), cy + ry + 4 + k, RED[2])
        im.set(cx, cy + ry + 4 + k, RED[3] if k < 6 else RED[1])
    im.rect(cx - 2, cy + ry + 11, cx + 1, cy + ry + 14, RED[3])
    im.hline(cx - 2, cx + 1, cy + ry + 14, RED[1])


def glow(boost=0.0):
    """Warm light pools, quantised into dithered bands (no gradients)."""
    g = Img(W, H)
    spots = [(250, 44, 150 + boost * 8, 1.0), (406, 44, 150 + boost * 8, 1.0), (320, 232, 190, 0.6)]
    levels = [(0.78, 92), (0.58, 66), (0.40, 46), (0.24, 28), (0.10, 14)]
    for y in range(H):
        for x in range(W):
            best = 0.0
            for (sx_, sy_, r, k) in spots:
                d = math.hypot(x - sx_, (y - sy_) * 1.1)
                v = max(0.0, 1 - d / r) ** 1.5 * k
                best = max(best, v)
            best += (bayer(x, y) - 0.5) * 0.12
            for th, a in levels:
                if best > th:
                    g.p[y][x] = (255, 214, 138, a)
                    break
    return g


def vignette():
    v = Img(W, H)
    levels = [(1.08, 150), (0.95, 112), (0.82, 78), (0.70, 46), (0.58, 22)]
    for y in range(H):
        for x in range(W):
            d = math.hypot((x - 320) / 372.0, (y - 214) / 236.0) + (bayer(x, y) - 0.5) * 0.09
            for th, a in levels:
                if d > th:
                    v.p[y][x] = (43, 26, 20, a)
                    break
    return v


def ghost():
    """Tiny friendly steam spirit (a nod to the reference's steam ghosts)."""
    g = Img(16, 20)
    fill_poly(g, [(1.8, 8), (14.2, 8), (14.2, 17), (12, 15.2), (10, 17.4), (8, 15.2), (6, 17.4), (4, 15.2), (1.8, 17)], CREAM[3])
    shade_ellipse(g, 8, 8, 6.4, 6.4, CREAM[2:], light=(-0.4, -0.8, 0.5), rim=False)
    for y in range(20):
        for x in range(16):
            if g.solid(x, y) and y > 8:
                g.set(x, y, CREAM[4] if x < 5 else (CREAM[2] if x > 11 else CREAM[3]))
    for p in ((5, 8), (5, 9), (10, 8), (10, 9)):
        g.set(*p, OUT)
    g.set(5, 8, IVORY)
    g.set(10, 8, IVORY)
    g.set(3, 10, BLUSH); g.set(12, 10, BLUSH)
    g.set(7, 11, RED[1]); g.set(8, 12, RED[1]); g.set(9, 11, RED[1])
    return outline(g)


def shelf(im, x0=462, x1=639):
    im.rect(x0, 6, x1, 106, WOOD[0])
    for y in range(6, 107):
        for x in range(x0, x1 + 1):
            if (x + y) % 9 == 0:
                im.set(x, y, WOOD[1])
    im.rect(x0 - 6, 6, x0, 112, WOOD[3]); im.vline(x0 - 6, 6, 112, WOOD[6]); im.vline(x0, 6, 112, WOOD[1])
    for sy in (46, 82):
        im.rect(x0, sy, x1, sy + 1, WOOD[8])
        im.rect(x0, sy + 2, x1, sy + 6, WOOD[5])
        im.hline(x0, x1, sy + 6, WOOD[3])
        im.hline(x0, x1, sy + 7, WOOD[0]); im.hline(x0, x1, sy + 8, WOOD[0])
        for bx in (x0 + 14, x1 - 20):
            for k in range(5):
                im.hline(bx + k // 2, bx + 4 - k // 2, sy + 9 + k, WOOD[2])


# --------------------------------------------------------------------------- board
def tile(state='normal', seed=0, size=None):
    CELL = size or globals()['CELL']
    t = Img(CELL, CELL)
    planks(t, 0, 0, CELL - 1, CELL - 1, CELL, True, WOOD[4:9], 40 + seed, seam=False, knots=seed % 2 == 0)
    for i in range(CELL):
        t.set(i, 0, WOOD[1]); t.set(i, CELL - 1, WOOD[1]); t.set(0, i, WOOD[1]); t.set(CELL - 1, i, WOOD[1])
    for i in range(1, CELL - 1):
        t.set(i, 1, WOOD[8]); t.set(1, i, WOOD[8]); t.set(i, CELL - 2, WOOD[3]); t.set(CELL - 2, i, WOOD[3])
    if state == 'hover':
        t = tint(t, IVORY, 0.16)
        for (cx, cy, sx_, sy_) in ((2, 2, 1, 1), (CELL - 3, 2, -1, 1), (2, CELL - 3, 1, -1), (CELL - 3, CELL - 3, -1, -1)):
            for k in range(6):
                t.set(cx + sx_ * k, cy, GOLD[3]); t.set(cx, cy + sy_ * k, GOLD[3])
                t.set(cx + sx_ * k, cy + sy_, GOLD[1]); t.set(cx + sx_, cy + sy_ * k, GOLD[1])
    elif state == 'selected':
        t = tint(t, GOLD[3], 0.18)
        for i in range(CELL):
            for k in range(2):
                t.set(i, k + 1, GOLD[3]); t.set(i, CELL - 2 - k, GOLD[2]); t.set(k + 1, i, GOLD[3]); t.set(CELL - 2 - k, i, GOLD[2])
        for i in range(CELL):
            t.set(i, 0, OUT); t.set(i, CELL - 1, OUT); t.set(0, i, OUT); t.set(CELL - 1, i, OUT)
    elif state == 'invalid':
        t = tint(t, RED[3], 0.42)
        for k in range(8):
            t.set(CELL - 5 - k // 2 + (k % 2), 4 + k, RED[1]); t.set(4 + k, 4 + k, RED[1])
    elif state == 'frozen':
        t = tint(tint(t, ICE[0], 0.55), ICE[2], 0.35)
        for (cx, cy, sx_, sy_) in ((2, 2, 1, 1), (CELL - 3, 2, -1, 1), (2, CELL - 3, 1, -1), (CELL - 3, CELL - 3, -1, -1)):
            for k in range(6):
                t.set(cx + sx_ * k, cy + sy_ * (k // 2), ICE[4]); t.set(cx + sx_ * (k // 2), cy + sy_ * k, ICE[3])
        t.line(6, 22, 14, 18, ICE[4]); t.line(14, 18, 18, 24, ICE[3]); t.line(20, 8, 26, 12, ICE[4])
    elif state == 'win':
        t = tint(t, GOLD[4], 0.4)
        for (px_, py_) in ((4, 4), (CELL - 5, 6), (6, CELL - 6), (CELL - 6, CELL - 5)):
            sp.sparkle(t, px_, py_)
    return t


def board_frame(n=BOARD_N, w=None):
    w = w or (FRAME * 2 + n * CELL + (n - 1) * GAP)
    f = Img(w, w)
    f.rect(0, 0, w - 1, w - 1, WOOD[4])
    planks(f, 0, 0, w - 1, 9, 10, False, WOOD[3:8], 21, knots=False)
    planks(f, 0, w - 10, w - 1, w - 1, 10, False, WOOD[2:7], 22, knots=False)
    planks(f, 0, 10, 9, w - 11, 10, True, WOOD[3:8], 23, knots=False)
    planks(f, w - 10, 10, w - 1, w - 11, 10, True, WOOD[2:7], 24, knots=False)
    f.hline(0, w - 1, 0, WOOD[8]); f.vline(0, 0, w - 1, WOOD[8])
    f.hline(0, w - 1, w - 1, WOOD[1]); f.vline(w - 1, 0, w - 1, WOOD[1])
    for k in range(10):                       # mitred corners
        f.set(k, k, WOOD[1]); f.set(w - 1 - k, k, WOOD[1]); f.set(k, w - 1 - k, WOOD[1]); f.set(w - 1 - k, w - 1 - k, WOOD[1])
    for (cx, cy) in ((4, 4), (w - 7, 4), (4, w - 7), (w - 7, w - 7)):     # brass studs
        f.rect(cx, cy, cx + 2, cy + 2, BRASS[3]); f.set(cx, cy, BRASS[4]); f.hline(cx, cx + 2, cy + 2, BRASS[1])
    # dark recess
    f.rect(10, 10, w - 11, w - 11, WOOD[0])
    for y in range(10, w - 10):
        for x in range(10, w - 10):
            if (x * 3 + y * 5) % 11 == 0:
                f.set(x, y, WOOD[1])
    f.hline(10, w - 11, 10, DEEP); f.vline(10, 10, w - 11, DEEP)
    f.hline(10, w - 11, 11, DEEP); f.vline(11, 10, w - 11, DEEP)
    f.hline(10, w - 11, w - 11, WOOD[3]); f.vline(w - 11, 10, w - 11, WOOD[3])
    f.rect(0, 0, 0, 0, OUT)
    for i in range(w):
        f.set(i, 0, OUT); f.set(i, w - 1, OUT); f.set(0, i, OUT); f.set(w - 1, i, OUT)
    return f


def board_with_tiles(states=None, n=BOARD_N):
    f = board_frame(n)
    states = states or {}
    for r in range(n):
        for c in range(n):
            f.blit(tile(states.get((c, r), 'normal'), (r * n + c) % 4), FRAME + c * (CELL + GAP), FRAME + r * (CELL + GAP), blend=False)
    return f


def mat(w=226, h=222):
    m = Img(w, h)
    m.rect(0, 0, w - 1, h - 1, CREAM[2])
    for y in range(h):
        for x in range(w):
            if (x + y) % 4 == 0:
                m.set(x, y, CREAM[1])
            if (x - y) % 12 == 0 or (x + y) % 12 == 6:
                m.set(x, y, INDIGO[4])
    for (a, b) in ((0, 1), (3, 2)):
        for i in range(w):
            m.set(i, a + b - 1 if False else 2 + a, INDIGO[2]) if a == 0 else None
    for t_, col in ((0, INDIGO[2]), (1, INDIGO[2]), (2, CREAM[3]), (3, INDIGO[3])):
        for i in range(w):
            m.set(i, t_, col); m.set(i, h - 1 - t_, col)
        for i in range(h):
            m.set(t_, i, col); m.set(w - 1 - t_, i, col)
    return outline(m)


# --------------------------------------------------------------------------- scene
def build(pieces=True):
    im = Img(W, H, WOOD[2])
    planks(im, 0, 0, W - 1, 87, 20, True, WOOD[1:6], 11)
    im.rect(0, 86, W - 1, 87, WOOD[7])
    im.rect(0, 88, W - 1, 91, WOOD[5]); im.hline(0, W - 1, 92, WOOD[2]); im.hline(0, W - 1, 93, WOOD[0])
    planks(im, 0, 94, W - 1, LIP - 1, 9, False, WOOD[0:5], 12, knots=False)
    # re-cut wall regions that sit on the wainscot
    window(im)
    doorway(im)
    shelf(im)
    # shelf props
    im.blit(teapot(), 476, 46 - 22)
    im.blit(cup(), 510, 46 - 10)
    im.blit(cup(), 523, 46 - 10)
    im.blit(cup(), 516, 46 - 19)
    im.blit(bottle(GREEN[0:4]), 548, 46 - 24)
    im.blit(bottle([hx('#5a2f1a'), hx('#7a4a2c'), hx('#a86b3c'), hx('#c0814b')], label=True), 562, 46 - 24)
    im.blit(bonsai(), 586, 46 - 28)
    im.blit(cat(), 508, 82 - 18)
    im.blit(cup(), 570, 82 - 10)
    im.blit(cup(), 584, 82 - 10)
    # table
    planks(im, 0, LIP + 4, W - 1, H - 1, 17, False, WOOD[3:9], 33, contrast=1)
    im.rect(0, LIP - 4, W - 1, LIP - 3, WOOD[8])
    im.rect(0, LIP - 2, W - 1, LIP + 1, WOOD[6])
    im.hline(0, W - 1, LIP + 2, WOOD[3]); im.hline(0, W - 1, LIP + 3, WOOD[0])
    # steam spirits + sparkles floating by the lanterns
    gh = ghost()
    im.blit(gh, 214, 34)
    im.blit(gh.flipped(), 430, 52)
    for (sx_, sy_, big) in ((236, 26, True), (270, 18, False), (388, 14, False), (424, 36, True), (212, 66, False)):
        sp.sparkle(im, sx_, sy_, big)
    # contact shadow under the table lip
    for k in range(9):
        for x in range(W):
            im.blend(x, LIP + 4 + k, (43, 26, 20, 86 - k * 9))
    # table props: tea set (left), sake tray (right), standing sign, scattered petals
    im.blit(tray(), 40, 292)
    im.blit(teapot(), 50, 276)
    im.blit(cup(), 76, 284)
    im.blit(cup(), 86, 289)
    im.blit(tray(), 534, 286)
    im.blit(bottle([hx('#5a2f1a'), hx('#7a4a2c'), hx('#a86b3c'), hx('#c0814b')]), 548, 262)
    im.blit(bottle(GREEN[0:4], label=False), 562, 266)
    im.blit(cup(), 580, 288)
    sign = Img(40, 44)
    sign.rect(2, 2, 37, 33, WOOD[1])
    sign.rect(4, 4, 35, 31, INDIGO[0])
    sign.hline(4, 35, 4, INDIGO[1]); sign.vline(4, 4, 31, INDIGO[1])
    sign.hline(10, 29, 10, CREAM[1])
    for (a, b, c_, d) in ((9, 14, 15, 24), (15, 14, 9, 24)):
        sign.line(a, b, c_, d, CREAM[3])
    for yy in range(14, 25):
        for xx in range(22, 32):
            if abs(math.hypot(xx - 26.5, (yy - 19) * 1.0) - 5) < 0.9:
                sign.set(xx, yy, CREAM[3])
    sign.hline(10, 29, 28, CREAM[1])
    for k in (7, 32):
        sign.rect(k, 34, k + 2, 42, WOOD[2]); sign.vline(k, 34, 42, WOOD[5])
    im.blit(outline(sign), 412, 80)
    for (px_, py_) in ((466, 300), (480, 322), (452, 334), (520, 312), (600, 262), (586, 330), (160, 208), (120, 330),
                       (180, 250), (470, 200), (176, 300), (440, 260)):
        im.set(px_, py_, PINK[3]); im.set(px_ + 1, py_, PINK[2]); im.set(px_, py_ + 1, PINK[1])
    # mat + board
    mt = mat(252, 222)
    im.blit(mt, 194, 132)
    bd = board_with_tiles({(3, 3): 'hover', (4, 2): 'frozen', (1, 2): 'invalid', (3, 1): 'selected'})
    bx, by = 217, 137
    for k in range(4):          # soft contact shadow
        im.rect(bx + 3, by + bd.h + k - 1, bx + bd.w + 3, by + bd.h + k, WOOD[0]) if False else None
    sh = Img(bd.w + 6, bd.h + 6)
    for y in range(sh.h):
        for x in range(sh.w):
            if x >= 4 and y >= 4 and (x + y) % 2 == 0:
                sh.set(x, y, (43, 26, 20, 150))
    im.blit(sh, bx, by)
    im.blit(bd, bx, by, blend=False)
    for (lx, lt) in ((250, 14), (406, 14)):
        pass
    base = im.copy()
    placements = {
        'daruma': [(0, 0), (1, 1), (2, 2), (4, 3), (1, 4)],
        'mochi': [(1, 0), (2, 0), (0, 1), (3, 2), (2, 3)],
        'bomb': [(3, 1)], 'flame': [(4, 4)], 'demon': [(0, 4)], 'chest': [(3, 4)],
    }
    return base, placements, (bx, by)


def pieces_overlay(im, placements, origin):
    bx, by = origin
    sheets = {'daruma': sp.daruma_idle, 'mochi': sp.mochi_idle, 'bomb': sp.bomb_idle,
              'flame': sp.flame_idle, 'demon': sp.demon_idle, 'chest': sp.chest_idle}
    sh = sp.shadow()
    for name, cells in placements.items():
        fr = sheets[name]()
        for i, (c, r) in enumerate(cells):
            tx = bx + FRAME + c * (CELL + GAP)
            ty = by + FRAME + r * (CELL + GAP)
            im.blit(sh, tx + 5, ty + 24)
            im.blit(fr[i % len(fr)] if name in ('daruma', 'mochi') and i % 2 else fr[0], tx + 1, ty + 1)
    return im


def compose():
    base, placements, origin = build()
    full = base.copy()
    pieces_overlay(full, placements, origin)
    full.blit(glow(), 0, 0)
    lantern(full, 250, 0)
    lantern(full, 406, 0)
    full.blit(glow(), 0, 0) if False else None
    full.blit(vignette(), 0, 0)
    return base, full, placements, origin
