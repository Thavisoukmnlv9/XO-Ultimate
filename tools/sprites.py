"""Characters, items and FX for PIXEL XO. All base frames are 32x32 and drawn WITHOUT an
outline; frames are derived by pixel transforms and then outlined, so line weight stays 1px."""
import math
from pxlib import *

S = 32
BOMBRAMP = [hx('#1d1713'), hx('#2e2a38'), hx('#433d55'), hx('#5f5a78'), hx('#7d7898')]


# --------------------------------------------------------------------------- small helpers
def eyes(im, kind, x, y, col=OUT, hi=IVORY, tall=False):
    """One eye at top-left (x, y). 4x4 round (Daruma) or 2x3 tall (Mochi)."""
    if tall:
        pats = {'open': ["oo", "ho", "oo"],
                'closed': ["..", "oo", ".."],
                'happy': ["..", "oo", "o."],
                'hurt': ["o.", "oo", "o."],
                'dizzy': ["o.", "oo", "o."]}
    else:
        pats = {'open': [".oo.", "ohoo", "oooo", ".oo."],
                'closed': ["....", "....", "oooo", "...."],
                'happy': ["....", ".oo.", "o..o", "...."],
                'dizzy': ["o..o", ".oo.", ".oo.", "o..o"],
                'hurt': ["o...", ".oo.", ".oo.", "o..."]}
    for j, row in enumerate(pats[kind]):
        for i, ch in enumerate(row):
            if ch == 'o':
                im.set(x + i, y + j, col)
            elif ch == 'h':
                im.set(x + i, y + j, hi)


def finish(im):
    return outline(im, OUT)


# --------------------------------------------------------------------------- Daruma (X)
def daruma(eye='open', mouth='smile'):
    im = Img(S, S)
    shade_ellipse(im, 16, 18, 12.5, 12.3, RED)
    # gold face ring + cream face mask
    shade_ellipse(im, 16, 14.0, 9.6, 7.9, GOLD[1:], light=(-0.4, -0.8, 0.5), rim=False)
    shade_ellipse(im, 16, 14.2, 8.4, 6.7, CREAM[1:], light=(-0.3, -0.8, 0.6), rim=False)
    # belly: the X, tied as a gold cord
    cord = set()

    def stroke(x0, y0, x1, y1):
        n = max(abs(x1 - x0), abs(y1 - y0))
        for i in range(n + 1):
            x = round(x0 + (x1 - x0) * i / n)
            y = round(y0 + (y1 - y0) * i / n)
            cord.add((x, y))
            cord.add((x + 1, y))

    stroke(9, 22, 21, 29)
    stroke(22, 22, 10, 29)
    for (x, y) in sorted(cord):
        if not im.solid(x, y):
            continue
        below, above = (x, y + 1) in cord, (x, y - 1) in cord
        im.set(x, y, GOLD[1] if not below else (GOLD[4] if not above else GOLD[3]))
    im.set(15, 25, GOLD[2])
    im.set(16, 25, GOLD[2])
    # face
    for bx in (11, 18):
        im.hline(bx, bx + 2, 10, WOOD[2])
    eyes(im, eye, 10, 12)
    eyes(im, eye if eye != 'hurt' else 'hurt', 18, 12)
    im.hline(9, 11, 16, BLUSH)
    im.hline(20, 22, 16, BLUSH)
    if mouth == 'smile':
        im.set(15, 17, RED[0]); im.set(17, 17, RED[0]); im.set(16, 18, RED[0])
    else:  # open
        im.hline(15, 17, 17, RED[0]); im.set(15, 18, RED[0]); im.set(17, 18, RED[0]); im.set(16, 18, BLUSH2)
    return im


# --------------------------------------------------------------------------- Mochi (O)
def mochi(eye='open', mouth='w'):
    im = Img(S, S)
    shade_ellipse(im, 16, 19.5, 13, 10.2, CREAM, light=(-0.45, -0.75, 0.5),
                  mask=lambda x, y: y <= 29)
    for (x, y) in ((8, 13), (11, 11), (7, 17), (23, 12), (25, 16), (20, 10), (13, 12)):
        if im.solid(x, y):
            im.set(x, y, IVORY)
    for (x, y) in ((22, 25), (26, 22), (9, 26)):
        if im.solid(x, y):
            im.set(x, y, CREAM[0])
    # the O: a matcha ring around the belly
    cx, cy = 16.0, 24.4
    for y in range(18, 31):
        for x in range(7, 26):
            if not im.solid(x, y):
                continue
            dx, dy = (x + 0.5 - cx) / 7.6, (y + 0.5 - cy) / 5.2
            do = dx * dx + dy * dy
            di = ((x + 0.5 - cx) / 3.9) ** 2 + ((y + 0.5 - cy) / 2.5) ** 2
            if do <= 1 and di > 1:
                s = -(dx * 0.5 + dy * 0.8)
                if do > 0.72 and s < 0.2:
                    c = GREEN[1]
                elif s > 0.4:
                    c = GREEN[5]
                elif s > 0.05:
                    c = GREEN[4]
                elif s > -0.35:
                    c = GREEN[3]
                else:
                    c = GREEN[2]
                im.set(x, y, c)
    # leaf
    leaf = Img(S, S)
    fill_poly(leaf, [(15, 9.8), (14.4, 6.2), (17, 3.6), (21.6, 3.6), (21, 7.2), (18, 9.2)], GREEN[3])
    for y in range(S):
        for x in range(S):
            if leaf.solid(x, y):
                if not leaf.solid(x, y - 1):
                    leaf.set(x, y, GREEN[5])
                elif not leaf.solid(x, y + 1) or not leaf.solid(x + 1, y):
                    leaf.set(x, y, GREEN[2])
    leaf.line(15, 9, 20, 5, GREEN[6])
    im.blit(leaf, 0, 0, blend=False)
    im.set(15, 10, GREEN[1])
    # face
    eyes(im, eye, 11, 13, tall=True)
    eyes(im, eye, 19, 13, tall=True)
    im.hline(8, 10, 16, BLUSH)
    im.hline(21, 23, 16, BLUSH)
    if mouth == 'w':
        for p in ((14, 17), (16, 17), (18, 17), (15, 18), (17, 18)):
            im.set(*p, RED[0])
    else:
        im.hline(15, 17, 17, RED[0]); im.set(16, 18, BLUSH2); im.set(15, 18, RED[0]); im.set(17, 18, RED[0])
    return im


# --------------------------------------------------------------------------- Bomb
def spark(im, x, y, phase):
    """Fuse spark, 4 flicker phases."""
    pats = [[(0, 0, IVORY), (-1, 0, GOLD[3]), (1, 0, GOLD[3]), (0, -1, GOLD[3]), (0, 1, ORANGE[2])],
            [(0, 0, GOLD[4]), (-1, 0, ORANGE[2]), (1, 0, GOLD[3]), (0, -1, ORANGE[2]), (0, 1, GOLD[3]), (1, -1, ORANGE[1])],
            [(0, 0, IVORY), (-1, -1, GOLD[3]), (1, 1, GOLD[3]), (1, -1, ORANGE[2]), (-1, 1, ORANGE[2]), (0, -1, GOLD[4])],
            [(0, 0, GOLD[4]), (-1, 0, GOLD[3]), (1, 0, ORANGE[2]), (0, -1, GOLD[3]), (0, 1, ORANGE[1]), (-1, 1, ORANGE[1])]]
    for dx, dy, c in pats[phase % 4]:
        im.set(x + dx, y + dy, c)


def bomb(spark_phase=0, eye='open'):
    im = Img(S, S)
    shade_ellipse(im, 15.5, 20.3, 11.3, 10.2, BOMBRAMP)
    for p in ((9, 13), (10, 12), (8, 14), (9, 12)):
        im.set(*p, IVORY)
    # brass cap
    im.hline(11, 20, 6, BRASS[3])
    im.rect(12, 7, 19, 10, BRASS[2])
    im.vline(12, 7, 10, BRASS[4])
    im.vline(19, 7, 10, BRASS[1])
    im.hline(12, 19, 10, BRASS[1])
    # fuse
    for i, p in enumerate(((15, 5), (16, 4), (17, 4), (18, 3), (19, 3), (20, 2))):
        im.set(*p, WOOD[7] if i % 2 == 0 else CREAM[1])
    spark(im, 21, 2, spark_phase)
    # angry-cute face
    if eye == 'open':
        for ex in (9, 18):
            pat = [".iii.", "iiiii", "iiiii", "iiiii", ".iii."]
            for j, row in enumerate(pat):
                for i, ch in enumerate(row):
                    if ch == 'i':
                        im.set(ex + i, 17 + j, IVORY)
        for (px, py) in ((11, 19), (12, 19), (11, 20), (12, 20), (18, 19), (19, 19), (18, 20), (19, 20)):
            im.set(px, py, OUT)
        for (px, py) in ((11, 19), (19, 19)):
            im.set(px, py, BOMBRAMP[4])
    else:
        im.hline(9, 13, 19, ORANGE[2]); im.hline(18, 22, 19, ORANGE[2])
    for p in ((8, 15), (9, 15), (10, 16), (11, 16), (23, 15), (22, 15), (21, 16), (20, 16)):
        im.set(*p, ORANGE[2])
    im.hline(13, 18, 24, RED[1]); im.hline(14, 17, 25, RED[1])
    for p in ((13, 24), (18, 24), (13, 25), (18, 25)):
        im.set(*p, IVORY)
    im.hline(7, 8, 22, BLUSH2)
    im.hline(23, 24, 22, BLUSH2)
    return im


# --------------------------------------------------------------------------- Extra-turn flame
def sparkle(im, x, y, big=False):
    im.set(x, y, IVORY)
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        im.set(x + dx, y + dy, GOLD[3])
    if big:
        for dx, dy in ((2, 0), (-2, 0), (0, 2), (0, -2)):
            im.set(x + dx, y + dy, GOLD[4])


def flame(phase=0.0, spark_set=0, eye='open'):
    im = Img(S, S)
    for y in range(4, 30):
        t = (y - 4) / 25.0
        if t < 0.7:
            w = 10.5 * math.sin(t / 0.7 * math.pi / 2) ** 1.25
        else:
            w = 10.5 * math.sqrt(max(0.0, 1 - ((t - 0.7) / 0.3) ** 2))
        xc = 15.5 + 5.5 * (1 - t) ** 2.2 + 1.1 * math.sin(t * 6 + phase) * (1 - t * 0.5)
        if w < 0.6:
            w = 0.6
        for x in range(int(xc - w) - 1, int(xc + w) + 2):
            u = abs(x + 0.5 - xc) / w
            if u > 1:
                continue
            v = (1 - u) * (0.55 + 0.45 * t) + (bayer(x, y) - 0.5) * 0.07
            if v < 0.2:
                c = ORANGE[1]
            elif v < 0.38:
                c = ORANGE[2]
            elif v < 0.55:
                c = GOLD[2]
            elif v < 0.74:
                c = GOLD[3]
            else:
                c = GOLD[4]
            im.set(x, y, c)
    ex = 15.5 + 5.5 * (1 - 0.64) ** 2.2
    lx, rx_ = int(ex) - 3, int(ex) + 2
    if eye == 'open':
        for bx in (lx, rx_):
            im.rect(bx, 19, bx + 1, 21, OUT)
            im.set(bx, 19, IVORY)
    else:
        im.hline(lx, lx + 1, 20, OUT); im.hline(rx_, rx_ + 1, 20, OUT)
    im.hline(int(ex) - 1, int(ex) + 1, 23, RED[0])
    im.set(int(ex) - 2, 22, RED[0]); im.set(int(ex) + 2, 22, RED[0])
    im.hline(int(ex) - 5, int(ex) - 4, 22, BLUSH2); im.hline(int(ex) + 4, int(ex) + 5, 22, BLUSH2)
    sets = [[(5, 9, False), (27, 6, True), (26, 21, False)],
            [(6, 13, True), (26, 9, False), (4, 24, False)],
            [(4, 7, False), (28, 12, True), (27, 25, False)],
            [(7, 5, True), (27, 17, False), (5, 20, True)]]
    for (sx_, sy_, big) in sets[spark_set % 4]:
        sparkle(im, sx_, sy_, big)
    return im


# --------------------------------------------------------------------------- Demon (cute oni)
def demon(eye='open'):
    im = Img(S, S)
    # horns first (behind head)
    horn = Img(S, S)
    fill_poly(horn, [(9.5, 13.5), (8, 5.5), (14, 11.5)], CREAM[2])
    fill_poly(horn, [(22.5, 13.5), (24, 5.5), (18, 11.5)], CREAM[2])
    for y in range(S):
        for x in range(S):
            if horn.solid(x, y):
                if not horn.solid(x - 1, y):
                    horn.set(x, y, CREAM[4])
                elif not horn.solid(x + 1, y) or not horn.solid(x, y + 1):
                    horn.set(x, y, CREAM[0])
    im.blit(horn, 0, 0, blend=False)
    shade_ellipse(im, 16, 21, 10.6, 9.6, PLUM)
    # tail
    for p in ((26, 27), (27, 27), (28, 26), (29, 25), (29, 24), (28, 23)):
        im.set(*p, PLUM[2])
    for p in ((28, 22), (29, 22), (29, 23), (30, 22)):
        im.set(*p, RED[3])
    # gold horn bands
    for p in ((9, 11), (10, 11), (21, 11), (22, 11)):
        im.set(*p, GOLD[2])
    # eyes
    for ex in (9, 18):
        if eye == 'open':
            pat = [".hgg.", "ggogg", "ggogg", "ggogg", ".ggg."]
            for j, row in enumerate(pat):
                for i, ch in enumerate(row):
                    if ch == 'g':
                        im.set(ex + i, 16 + j, GOLD[3])
                    elif ch == 'h':
                        im.set(ex + i, 16 + j, GOLD[4])
                    elif ch == 'o':
                        im.set(ex + i, 16 + j, OUT)
        else:
            im.hline(ex, ex + 4, 19, GOLD[3])
    # grin + fangs
    im.set(11, 23, OUT); im.set(21, 23, OUT)
    im.hline(12, 20, 24, OUT)
    im.set(13, 25, IVORY); im.set(19, 25, IVORY)
    im.hline(7, 8, 21, BLUSH2); im.hline(24, 25, 21, BLUSH2)
    return im


# --------------------------------------------------------------------------- Mystery chest
def chest_parts(rng_seed=3):
    import random
    rnd = random.Random(rng_seed)
    body = Img(S, S)
    for y in range(17, 31):
        for x in range(4, 28):
            c = WOOD[5]
            if y == 17:
                c = WOOD[6]
            elif y >= 29:
                c = WOOD[2] if y == 29 else WOOD[1]
            elif y >= 27:
                c = WOOD[4]
            if x == 4:
                c = WOOD[6]
            elif x == 27:
                c = WOOD[3]
            body.set(x, y, c)
    for x in (9, 15, 21):
        body.vline(x, 18, 28, WOOD[2])
        body.vline(x + 1, 18, 28, WOOD[6])
    for _ in range(26):
        gx, gy = rnd.randrange(5, 27), rnd.randrange(18, 28)
        body.hline(gx, gx + rnd.randrange(2, 5), gy, WOOD[rnd.choice((3, 4, 6))])
    lid = Img(S, S)
    shade_ellipse(lid, 15.5, 17.2, 12, 9.8, WOOD[1:8], light=(-0.4, -0.8, 0.5), rim=False,
                  mask=lambda x, y: y <= 17)
    for x in range(4, 28):
        lid.set(x, 17, BRASS[3]) if lid.solid(x, 17) else None
    # brass bands
    for part in (lid, body):
        for bx in (7, 22):
            for y in range(S):
                if part.solid(bx, y) and part.solid(bx + 2, y):
                    part.set(bx, y, BRASS[4])
                    part.set(bx + 1, y, BRASS[3])
                    part.set(bx + 2, y, BRASS[1])
    for y in (18, 29):
        pass
    body.hline(4, 27, 30, WOOD[0])
    # lock plate + keyhole
    body.rect(14, 16, 17, 22, BRASS[3])
    body.vline(14, 16, 22, BRASS[4]); body.vline(17, 16, 22, BRASS[1]); body.hline(14, 17, 22, BRASS[1])
    body.set(15, 18, OUT); body.set(16, 18, OUT); body.set(15, 19, OUT); body.set(16, 19, OUT); body.set(15, 20, OUT)
    for p in ((5, 19), (26, 19), (5, 28), (26, 28)):
        body.set(*p, BRASS[4])
    # glowing question mark on the lid
    q = [".gg.", "g..g", "...g", "..g.", ".g..", "....", ".g.."]
    for j, row in enumerate(q):
        for i, ch in enumerate(row):
            if ch == 'g' and lid.solid(14 + i, 8 + j):
                lid.set(14 + i, 8 + j, GOLD[4])
    return lid, body


def chest(open_f=0.0, glint=0):
    lid, body = chest_parts()
    im = Img(S, S)
    if open_f > 0:
        # opening glow
        for x in range(5, 27):
            im.set(x, 16, IVORY if open_f > 0.5 else GOLD[4])
        body = body.copy()
        body.rect(5, 17, 26, 18, GOLD[3] if open_f < 0.6 else GOLD[4])
        body.hline(5, 26, 17, IVORY)
        # light rays rising out of the chest
        for rx_, h0 in ((10, 8), (13, 12), (16, 14), (19, 11), (22, 7)):
            top = 16 - int(h0 * open_f)
            for y in range(top, 16):
                if (y - top) % 4 != 3:
                    im.set(rx_, y, IVORY if y - top < 2 else GOLD[3])
        im.blit(body, 0, 0, blend=False)
        # raise lid and foreshorten it
        l2 = transform(lid, sy=1 - 0.6 * open_f, dy=-round(9 * open_f), anchor=(15.5, 17))
        l2 = transform(l2, sx=1 - 0.12 * open_f, anchor=(15.5, 17))
        im.blit(l2, 0, 0, blend=False)
    else:
        im.blit(body, 0, 0, blend=False)
        im.blit(lid, 0, 0, blend=False)
    if glint:
        pos = [(8, 21), (24, 10), (12, 26)][glint % 3]
        sparkle(im, pos[0], pos[1] - 1)
    return im


# --------------------------------------------------------------------------- FX
def explosion_frame(i, n=8, size=96):
    """Pixel fireball: jagged radius, banded core, dithered smoke, flung sparks."""
    im = Img(size, size)
    c = size / 2.0
    t = i / (n - 1.0)
    grow = math.sin(min(1.0, t * 1.5) * math.pi / 2)
    r = 8 + 36 * grow
    fade = max(0.0, (t - 0.55) / 0.45)
    for y in range(size):
        for x in range(size):
            dx, dy = x + 0.5 - c, y + 0.5 - c
            d = math.hypot(dx, dy)
            th = math.atan2(dy, dx)
            reff = r * (0.80 + 0.12 * math.cos(5 * th + i) + 0.08 * math.cos(9 * th - i * 2))
            u = d / reff if reff else 9
            if u > 1:
                continue
            if fade > 0 and bayer(x, y) < fade * 0.95 and u > 0.25:
                continue
            if u < 0.22 + 0.2 * (1 - grow):
                col = IVORY
            elif u < 0.42:
                col = GOLD[4]
            elif u < 0.58:
                col = GOLD[3]
            elif u < 0.74:
                col = ORANGE[2]
            elif u < 0.88:
                col = ORANGE[1]
            else:
                col = RED[3]
            if fade > 0.5:
                col = [WOOD[4], WOOD[5], WOOD[6]][min(2, int(u * 3))] if u > 0.5 else col
            im.set(x, y, col)
    # smoke ring puffs
    if t > 0.3:
        for k in range(10):
            a = k * math.tau / 10 + 0.3
            rr = r * (1.0 + 0.12 * math.sin(k * 3 + i)) + 4
            px, py = c + rr * math.cos(a), c + rr * math.sin(a)
            pr = 3.6 + 2 * t
            for y in range(int(py - pr) - 1, int(py + pr) + 2):
                for x in range(int(px - pr) - 1, int(px + pr) + 2):
                    if (x + 0.5 - px) ** 2 + (y + 0.5 - py) ** 2 <= pr * pr and bayer(x, y) >= fade * 0.9 * 0.8:
                        lit = (x + 0.5 - px) + (y + 0.5 - py) < 0
                        im.set(x, y, CREAM[2] if lit else CREAM[0])
    im2 = outline(im, OUT) if i < 4 else im
    if t > 0.9:   # last frame: only drifting smoke
        for y in range(size):
            for x in range(size):
                if im2.p[y][x] in (IVORY, GOLD[4], GOLD[3]) and math.hypot(x - c, y - c) < 14:
                    im2.p[y][x] = CLEAR
    # sparks
    for k in range(12):
        a = k * math.tau / 12 + i * 0.2
        rr = r * 1.05 + 6 + 4 * k % 5
        sx_, sy_ = int(c + rr * math.cos(a)), int(c + rr * math.sin(a))
        if 0 < sx_ < size - 1 and 0 < sy_ < size - 1 and fade < 0.8:
            im2.set(sx_, sy_, GOLD[3] if k % 2 else IVORY)
            if k % 3 == 0:
                im2.set(sx_ + 1, sy_, ORANGE[2])
    return im2


def puff(i, n=6, size=32):
    """Cream smoke puff ring (demon appears / piece lands)."""
    im = Img(size, size)
    c = size / 2.0
    t = i / (n - 1.0)
    for k in range(7):
        if t > 0.6 and k % 2:      # later frames: the cloud thins out blob by blob
            continue
        a = k * math.tau / 7 + 0.4
        rr = 3 + 11 * math.sin(min(1.0, t * 1.2) * math.pi / 2)
        px, py = c + rr * math.cos(a), c + 2 + rr * math.sin(a) * 0.8
        pr = (3.4 + 1.2 * t) * (1.0 - 0.45 * max(0.0, t - 0.5))
        for y in range(int(py - pr) - 1, int(py + pr) + 2):
            for x in range(int(px - pr) - 1, int(px + pr) + 2):
                if (x + 0.5 - px) ** 2 + (y + 0.5 - py) ** 2 <= pr * pr:
                    lit = (x + 0.5 - px) + (y + 0.5 - py) < 0.5
                    im.set(x, y, CREAM[4] if lit else CREAM[2])
    return outline(im, OUT)


def dust(i, n=4):
    im = Img(32, 12)
    t = i / (n - 1.0)
    for side in (-1, 1):
        px = 16 + side * (4 + 9 * t)
        py = 8 - 3 * t
        pr = 2.4 - 1.0 * t
        for y in range(12):
            for x in range(32):
                if (x + 0.5 - px) ** 2 + (y + 0.5 - py) ** 2 <= pr * pr:
                    im.set(x, y, CREAM[2] if bayer(x, y) > t * 0.7 else CLEAR)
    return im


def shadow(w=24, h=8):
    im = Img(w, h)
    for y in range(h):
        for x in range(w):
            dx, dy = (x + 0.5 - w / 2) / (w / 2), (y + 0.5 - h / 2) / (h / 2)
            d = dx * dx + dy * dy
            if d <= 1:
                a = 110 if d < 0.55 else (70 if bayer(x, y) < 0.6 else 0)
                if a:
                    im.set(x, y, (43, 26, 20, a))
    return im


# --------------------------------------------------------------------------- animation sets
def prep(im, **kw):
    return finish(transform(im, **kw))


def daruma_idle():
    return [prep(daruma('open'), shear=-0.05),
            prep(daruma('open'), shear=0.0, sy=1.015),
            prep(daruma('open'), shear=0.05),
            prep(daruma('closed'), shear=0.0)]


def daruma_place():
    d, h = daruma('open'), daruma('happy', 'open')
    return [prep(d, sx=0.88, sy=1.14, dy=-3),
            prep(d, sx=1.18, sy=0.80),
            prep(d, sx=0.94, sy=1.08),
            prep(h, sx=1.05, sy=0.95),
            prep(h, sx=0.98, sy=1.03),
            prep(h)]


def mochi_idle():
    return [prep(mochi('open')),
            prep(mochi('open'), sx=1.03, sy=0.96),
            prep(mochi('open'), sx=1.06, sy=0.92),
            prep(mochi('closed'), sx=1.03, sy=0.96)]


def mochi_place():
    m, h = mochi('open'), mochi('happy', 'o')
    return [prep(m, sx=0.86, sy=1.16, dy=-3),
            prep(m, sx=1.22, sy=0.74),
            prep(m, sx=0.92, sy=1.10),
            prep(h, sx=1.08, sy=0.90),
            prep(h, sx=0.97, sy=1.04),
            prep(h)]


def bomb_idle():
    return [prep(bomb(0), dy=0), prep(bomb(1), dy=-1), prep(bomb(2), dy=-1, sx=1.02, sy=1.02), prep(bomb(3), dy=0)]


def bomb_act():
    out = []
    for i, (s, tn, dxs) in enumerate([(1.0, 0.0, 0), (1.07, 0.2, -1), (1.13, 0.35, 1), (1.18, 0.5, -1),
                                      (1.23, 0.7, 1), (1.12, 1.0, 0)]):
        im = bomb(i + 1, eye='x' if False else 'open')
        im = tint(im, (255, 120, 80) if tn < 0.9 else (255, 246, 227), tn)
        out.append(prep(im, sx=s, sy=s, dx=dxs))
    return out


def flame_idle():
    return [prep(flame(0.0, 0), dy=0), prep(flame(1.6, 1), dy=-1), prep(flame(3.2, 2), dy=0),
            prep(flame(4.8, 3, 'closed'), dy=-1)]


def flame_act():
    out = []
    for i, (s, tn) in enumerate([(1.0, 0.0), (1.1, 0.2), (1.2, 0.45), (1.28, 0.7), (1.2, 0.4), (1.1, 0.15)]):
        im = tint(flame(i * 1.1, i), GOLD[4], tn)
        out.append(prep(im, sx=s, sy=s, dy=-i % 2))
    return out


def demon_idle():
    return [prep(demon('open'), sy=1.0), prep(demon('open'), sy=0.98, sx=1.01),
            prep(demon('open'), sy=0.96, sx=1.02), prep(demon('closed'), sy=0.98, sx=1.01)]


def demon_act():
    out = []
    d = demon('open')
    for i, (s, dy) in enumerate([(0.30, 0), (0.62, 0), (1.18, 0), (0.92, 0), (1.06, 0), (1.0, 0)]):
        fr = prep(d, sx=s, sy=s)
        p = puff(i)
        fr = fr.copy()
        if i < 5:
            fr.blit(p, 0, 0)
        out.append(fr)
    return out


def chest_idle():
    return [prep(chest(0, 0), dy=0), prep(chest(0, 1), dy=0), prep(chest(0, 0), dy=-1), prep(chest(0, 2), dy=0)]


def chest_act():
    return [prep(chest(f, g)) for f, g in ((0.0, 0), (0.15, 0), (0.35, 0), (0.55, 1), (0.75, 2), (0.9, 1), (1.0, 2),
                                           (1.0, 0))]
