"""Tea-house background pieces and board assets for the game (layered, reusable)."""
import math
from pxlib import *
import sprites as sp
import scene as sc

TILE_SIZES = [32, 36, 40, 44, 48, 52]


def crop(img):
    xs, ys = [], []
    for y in range(img.h):
        for x in range(img.w):
            if img.p[y][x][3]:
                xs.append(x)
                ys.append(y)
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    o = Img(x1 - x0 + 1, y1 - y0 + 1)
    for y in range(o.h):
        for x in range(o.w):
            o.p[y][x] = img.p[y0 + y][x0 + x]
    return o


def wall_tile():
    im = Img(160, 96)
    planks(im, 0, 0, 159, 95, 20, True, WOOD[1:6], 11)
    return im


def wainscot():
    im = Img(160, 38)
    im.rect(0, 0, 159, 1, WOOD[7])
    im.rect(0, 2, 159, 5, WOOD[5])
    im.hline(0, 159, 6, WOOD[2])
    im.hline(0, 159, 7, WOOD[0])
    planks(im, 0, 8, 159, 37, 10, False, WOOD[0:5], 12, knots=False)
    return im


def table_tile():
    im = Img(136, 68)
    planks(im, 0, 0, 135, 67, 17, False, WOOD[3:9], 33)
    return im


def lip():
    im = Img(64, 20)
    im.rect(0, 0, 63, 1, WOOD[8])
    im.rect(0, 2, 63, 5, WOOD[6])
    im.hline(0, 63, 6, WOOD[3])
    im.hline(0, 63, 7, WOOD[0])
    for k in range(12):
        im.rect(0, 8 + k, 63, 8 + k, (43, 26, 20, max(0, 90 - k * 8)))
    return im


def window():
    im = Img(640, 360)
    sc.window(im)
    return crop(im)


def doorway():
    im = Img(640, 360)
    sc.doorway(im, y1=sc.LIP - 1)
    return crop(im)


def shelf():
    im = Img(640, 360)
    sc.shelf(im)
    im.blit(sc.teapot(), 476, 46 - 22)
    im.blit(sc.cup(), 510, 46 - 10)
    im.blit(sc.cup(), 523, 46 - 10)
    im.blit(sc.cup(), 516, 46 - 19)
    im.blit(sc.bottle(GREEN[0:4]), 548, 46 - 24)
    im.blit(sc.bottle([hx('#5a2f1a'), hx('#7a4a2c'), hx('#a86b3c'), hx('#c0814b')]), 562, 46 - 24)
    im.blit(sc.bonsai(), 586, 46 - 28)
    im.blit(sc.cat(), 508, 82 - 18)
    im.blit(sc.cup(), 570, 82 - 10)
    im.blit(sc.cup(), 584, 82 - 10)
    return crop(im)


def lantern():
    im = Img(80, 100)
    sc.lantern(im, 40, 2)
    return crop(im)


def glow(boost=0, size=200):
    g = Img(size, size)
    c = size / 2.0
    levels = [(0.78, 92), (0.58, 66), (0.40, 46), (0.24, 28), (0.10, 14)]
    r = c - 2 + boost * 3
    for y in range(size):
        for x in range(size):
            d = math.hypot(x + 0.5 - c, y + 0.5 - c)
            v = max(0.0, 1 - d / r) ** 1.5 + (bayer(x, y) - 0.5) * 0.12
            for th, a in levels:
                if v > th:
                    g.p[y][x] = (255, 214, 138, a)
                    break
    return g


def tea_set():
    im = Img(64, 40)
    im.blit(sc.tray(), 2, 24)
    im.blit(sc.teapot(), 12, 8)
    im.blit(sc.cup(), 38, 16)
    im.blit(sc.cup(), 48, 21)
    return crop(im)


def sake_set():
    im = Img(60, 52)
    im.blit(sc.tray(), 4, 36)
    im.blit(sc.bottle([hx('#5a2f1a'), hx('#7a4a2c'), hx('#a86b3c'), hx('#c0814b')]), 16, 12)
    im.blit(sc.bottle(GREEN[0:4], label=False), 30, 16)
    im.blit(sc.cup(), 44, 38)
    return crop(im)


def sign():
    im = Img(60, 60)
    s = Img(40, 44)
    s.rect(2, 2, 37, 33, WOOD[1])
    s.rect(4, 4, 35, 31, INDIGO[0])
    s.hline(4, 35, 4, INDIGO[1]); s.vline(4, 4, 31, INDIGO[1])
    s.hline(10, 29, 10, CREAM[1])
    for (a, b, c_, d) in ((9, 14, 15, 24), (15, 14, 9, 24)):
        s.line(a, b, c_, d, CREAM[3])
    for yy in range(14, 25):
        for xx in range(22, 32):
            if abs(math.hypot(xx - 26.5, yy - 19) - 5) < 0.9:
                s.set(xx, yy, CREAM[3])
    s.hline(10, 29, 28, CREAM[1])
    for k in (7, 32):
        s.rect(k, 34, k + 2, 42, WOOD[2]); s.vline(k, 34, 42, WOOD[5])
    return outline(s)


def board_frame9():
    return sc.board_frame(w=48)


def mat9():
    return sc.mat(46, 46)


def tile_sheet(size):
    frames = [sc.tile('normal', s, size) for s in range(4)]
    frames += [sc.tile(st, 0, size) for st in ('hover', 'selected', 'invalid', 'frozen', 'win')]
    return strip(frames)
